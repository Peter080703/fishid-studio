# =============================================================================
# Guardrail Financeiro + Kill-Switch Automático (100% Free Tier)
#
# Fluxo quando enable_budget_kill_switch = true:
#   GCP Billing Budget (ex.: R$ 10)
#     -> Pub/Sub Topic (10 GB/mês grátis)
#     -> Cloud Function Gen2 (2M invocações/mês grátis, min_instances = 0)
#     -> Desvincula faturamento do projeto automaticamente se gasto >= limite
# =============================================================================

locals {
  budget_enabled      = (var.enable_budget_alert || var.enable_budget_kill_switch) && var.billing_account_id != ""
  kill_switch_enabled = var.enable_budget_kill_switch && var.billing_account_id != ""
}

data "google_project" "current" {
  count      = local.budget_enabled ? 1 : 0
  project_id = var.project_id
}

# Tópico Pub/Sub para receber eventos do GCP Billing Budget
resource "google_pubsub_topic" "budget_alerts" {
  count   = local.kill_switch_enabled ? 1 : 0
  name    = "${local.name_prefix}-budget-alerts"
  project = var.project_id
  labels  = local.common_labels

  depends_on = [google_project_service.required]
}

# Orçamento mensal com alertas em 50%, 80% e 100%
resource "google_billing_budget" "free_tier_guard" {
  count = local.budget_enabled ? 1 : 0

  billing_account = var.billing_account_id
  display_name    = "FishID Studio (${var.environment}) — Limite ${var.monthly_budget_amount} ${var.budget_currency_code}"

  budget_filter {
    projects = ["projects/${data.google_project.current[0].number}"]
  }

  amount {
    specified_amount {
      currency_code = var.budget_currency_code
      units         = tostring(var.monthly_budget_amount)
    }
  }

  threshold_rules {
    threshold_percent = 0.5
  }

  threshold_rules {
    threshold_percent = 0.8
  }

  threshold_rules {
    threshold_percent = 1.0
  }

  dynamic "all_updates_rule" {
    for_each = local.kill_switch_enabled ? [1] : []
    content {
      pubsub_topic                   = google_pubsub_topic.budget_alerts[0].id
      schema_version                 = "1.0"
      disable_default_iam_recipients = false
    }
  }

  depends_on = [google_project_service.required]
}

# Service Account exclusiva do Kill-Switch (escopo restrito a este projeto)
resource "google_service_account" "kill_switch" {
  count        = local.kill_switch_enabled ? 1 : 0
  account_id   = "${local.name_prefix}-killswitch"
  display_name = "FishID Studio Budget Kill-Switch (${var.environment})"
  description  = "Service Account autorizada a desvincular o faturamento deste projeto ao atingir o teto de gastos."

  depends_on = [google_project_service.required]
}

# Permissão restrita ao projeto para desvincular o faturamento em emergência
resource "google_project_iam_member" "kill_switch_billing_manager" {
  count   = local.kill_switch_enabled ? 1 : 0
  project = var.project_id
  role    = "roles/billing.projectManager"
  member  = "serviceAccount:${google_service_account.kill_switch[0].email}"
}

# Empacota automaticamente o código Python do Kill-Switch
data "archive_file" "kill_switch_zip" {
  count       = local.kill_switch_enabled ? 1 : 0
  type        = "zip"
  source_dir  = "${path.module}/kill_switch"
  output_path = "${path.module}/.terraform/kill_switch.zip"
}

resource "google_storage_bucket_object" "kill_switch_source" {
  count  = local.kill_switch_enabled ? 1 : 0
  name   = "infra/kill_switch_${data.archive_file.kill_switch_zip[0].output_md5}.zip"
  bucket = google_storage_bucket.collected_data.name
  source = data.archive_file.kill_switch_zip[0].output_path
}

# Cloud Function Gen2 (Always Free, min_instance_count = 0, max_instance_count = 1)
resource "google_cloudfunctions2_function" "budget_kill_switch" {
  count       = local.kill_switch_enabled ? 1 : 0
  name        = "${local.name_prefix}-budget-kill-switch"
  location    = var.region
  description = "Desativa automaticamente o faturamento do projeto se o gasto atingir ${var.monthly_budget_amount} ${var.budget_currency_code}."
  labels      = local.common_labels

  build_config {
    runtime     = "python311"
    entry_point = "stop_billing"
    source {
      storage_source {
        bucket = google_storage_bucket.collected_data.name
        object = google_storage_bucket_object.kill_switch_source[0].name
      }
    }
  }

  service_config {
    min_instance_count    = 0
    max_instance_count    = 1
    available_memory      = "256M"
    timeout_seconds       = 60
    service_account_email = google_service_account.kill_switch[0].email

    environment_variables = {
      GCP_PROJECT_ID      = var.project_id
      KILL_SWITCH_DRY_RUN = tostring(var.kill_switch_dry_run)
    }
  }

  event_trigger {
    trigger_region = var.region
    event_type     = "google.cloud.pubsub.topic.v1.messagePublished"
    pubsub_topic   = google_pubsub_topic.budget_alerts[0].id
    retry_policy   = "RETRY_POLICY_DO_NOT_RETRY"
  }

  depends_on = [
    google_project_service.required,
    google_project_iam_member.kill_switch_billing_manager,
  ]
}
