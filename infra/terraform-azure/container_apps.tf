# =============================================================================
# Azure Container Apps (Consumption Plan)
#
# - Backend PRIVADO (`external_enabled = false`), acessível apenas internamente
#   pelo Frontend Streamlit dentro do mesmo Container App Environment
# - Frontend PÚBLICO via HTTPS
# - Scale-to-zero (`min_replicas = 0`) e teto padrão `max_replicas = 1`
# - Probes de startup, readiness e liveness configurados
# =============================================================================

# Log Analytics Workspace (PerGB2018, retenção mínima de 30 dias, cota diária controlada).
# Observação FinOps: cota diária reduz risco de volume excessivo, mas não garante custo zero absoluto.
resource "azurerm_log_analytics_workspace" "main" {
  name                = "law-${local.name_prefix}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = var.log_analytics_daily_quota_gb
  tags                = local.common_tags
}

resource "azurerm_container_app_environment" "main" {
  name                       = "cae-${local.name_prefix}"
  location                   = azurerm_resource_group.main.location
  resource_group_name        = azurerm_resource_group.main.name
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  tags                       = local.common_tags

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
}

resource "azurerm_container_app" "backend" {
  name                         = "fishid-${var.environment}-api"
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = azurerm_resource_group.main.name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"
  tags                         = local.common_tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.backend.id]
  }

  template {
    min_replicas = 0
    max_replicas = var.max_replicas

    http_scale_rule {
      name                = "http-concurrency"
      concurrent_requests = "10"
    }

    container {
      name   = "backend"
      image  = local.backend_image_uri
      cpu    = var.backend_cpu
      memory = var.backend_memory

      env {
        name  = "MODEL_PATH"
        value = "/tmp/${var.model_blob_name}"
      }
      env {
        name  = "AZURE_STORAGE_ACCOUNT_URL"
        value = azurerm_storage_account.main.primary_blob_endpoint
      }
      env {
        name  = "AZURE_STORAGE_CONTAINER_NAME"
        value = azurerm_storage_container.models.name
      }
      env {
        name  = "AZURE_STORAGE_BLOB_NAME"
        value = var.model_blob_name
      }
      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.backend.client_id
      }
      env {
        name  = "MODEL_SHA256"
        value = var.model_sha256
      }
      env {
        name  = "FISHID_MAX_UPLOAD_MB"
        value = tostring(var.max_upload_mb)
      }
      env {
        name  = "NORMALIZE_DIV_255"
        value = tostring(var.normalize_div_255)
      }
      env {
        name  = "PRESERVE_ASPECT_RATIO"
        value = tostring(var.preserve_aspect_ratio)
      }
      env {
        name  = "STORAGE_BACKEND"
        value = "local"
      }

      startup_probe {
        transport               = "HTTP"
        path                    = "/health/live"
        port                    = 8080
        initial_delay           = 5
        interval_seconds        = 10
        timeout                 = 5
        failure_count_threshold = 18
      }

      readiness_probe {
        transport               = "HTTP"
        path                    = "/health/ready"
        port                    = 8080
        interval_seconds        = 15
        timeout                 = 10
        failure_count_threshold = 6
      }

      liveness_probe {
        transport               = "HTTP"
        path                    = "/health/live"
        port                    = 8080
        interval_seconds        = 30
        timeout                 = 5
        failure_count_threshold = 3
      }
    }
  }

  # P0: Ingress exclusivamente INTERNO — inacessível da internet pública.
  ingress {
    external_enabled = false
    target_port      = 8080
    transport        = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  depends_on = [azurerm_role_assignment.backend_models_reader]
}

resource "azurerm_container_app" "frontend" {
  name                         = "fishid-${var.environment}-web"
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = azurerm_resource_group.main.name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"
  tags                         = local.common_tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.backend.id]
  }

  dynamic "secret" {
    for_each = var.pix_key != "" ? [1] : []
    content {
      name  = "pix-key"
      value = var.pix_key
    }
  }

  dynamic "secret" {
    for_each = var.pix_payload != "" ? [1] : []
    content {
      name  = "pix-payload"
      value = var.pix_payload
    }
  }

  dynamic "secret" {
    for_each = var.gdrive_folder_url != "" ? [1] : []
    content {
      name  = "gdrive-folder-url"
      value = var.gdrive_folder_url
    }
  }

  template {
    min_replicas = 0
    max_replicas = var.max_replicas

    http_scale_rule {
      name                = "http-concurrency"
      concurrent_requests = "20"
    }

    container {
      name   = "frontend"
      image  = local.frontend_image_uri
      cpu    = var.frontend_cpu
      memory = var.frontend_memory

      env {
        name  = "BACKEND_URL"
        value = "https://${azurerm_container_app.backend.ingress[0].fqdn}"
      }
      env {
        name  = "GITHUB_URL"
        value = var.github_url
      }
      env {
        name  = "CONTACT_EMAIL"
        value = var.contact_email
      }
      env {
        name  = "CONTACT_URL"
        value = "mailto:${var.contact_email}"
      }
      env {
        name  = "COAUTHOR_NAME"
        value = var.coauthor_name
      }
      env {
        name  = "SUPPORT_URL"
        value = var.support_url
      }
      env {
        name  = "EM_EXPERIMENTS_DIR"
        value = "/tmp/experimentos_em"
      }
      env {
        name  = "AZURE_STORAGE_ACCOUNT_URL"
        value = azurerm_storage_account.main.primary_blob_endpoint
      }
      env {
        name  = "AZURE_STORAGE_CONTAINER_NAME"
        value = azurerm_storage_container.models.name
      }
      env {
        name  = "AZURE_EM_BLOB_NAME"
        value = var.em_experiments_blob_name
      }
      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.backend.client_id
      }
      env {
        name  = "IDLE_TIMEOUT_MINUTES"
        value = tostring(var.frontend_idle_timeout_minutes)
      }

      dynamic "env" {
        for_each = var.pix_key != "" ? [1] : []
        content {
          name        = "PIX_KEY"
          secret_name = "pix-key"
        }
      }

      dynamic "env" {
        for_each = var.pix_payload != "" ? [1] : []
        content {
          name        = "PIX_PAYLOAD"
          secret_name = "pix-payload"
        }
      }

      dynamic "env" {
        for_each = var.gdrive_folder_url != "" ? [1] : []
        content {
          name        = "GDRIVE_FOLDER_URL"
          secret_name = "gdrive-folder-url"
        }
      }

      liveness_probe {
        transport               = "HTTP"
        path                    = "/_stcore/health"
        port                    = 8080
        interval_seconds        = 30
        timeout                 = 5
        failure_count_threshold = 3
      }

      readiness_probe {
        transport               = "HTTP"
        path                    = "/_stcore/health"
        port                    = 8080
        interval_seconds        = 15
        timeout                 = 5
        failure_count_threshold = 6
      }
    }
  }

  ingress {
    external_enabled = true
    target_port      = 8080
    transport        = "auto"

    dynamic "ip_security_restriction" {
      for_each = var.enable_cloudflare_origin_lockdown ? toset(var.cloudflare_ipv4_cidrs) : toset([])
      content {
        name             = "cf-${replace(replace(ip_security_restriction.value, ".", "-"), "/", "-")}"
        action           = "Allow"
        ip_address_range = ip_security_restriction.value
        description      = "Cloudflare edge proxy IPv4"
      }
    }

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
}
