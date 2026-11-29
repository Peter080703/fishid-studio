# =============================================================================
# Ativação automática das APIs necessárias no Google Cloud
# =============================================================================

locals {
  base_apis = [
    "run.googleapis.com",
    "artifactregistry.googleapis.com",
    "storage.googleapis.com",
    "iam.googleapis.com",
  ]

  budget_apis = var.enable_budget_alert || var.enable_budget_kill_switch ? [
    "billingbudgets.googleapis.com",
  ] : []

  kill_switch_apis = var.enable_budget_kill_switch ? [
    "pubsub.googleapis.com",
    "cloudfunctions.googleapis.com",
    "cloudbuild.googleapis.com",
    "eventarc.googleapis.com",
    "cloudbilling.googleapis.com",
  ] : []

  enabled_apis = toset(concat(local.base_apis, local.budget_apis, local.kill_switch_apis))
}

resource "google_project_service" "required" {
  for_each = local.enabled_apis

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}
