# =============================================================================
# Azure Container Apps (Consumption Plan — Always Free Grant)
#
# - Free Grant mensal: 180.000 vCPU-s + 360.000 GiB-s + 2 milhões de requisições
# - min_replicas = 0 -> desliga completamente quando ocioso (US$ 0)
# - max_replicas = 1 -> teto rígido de proteção contra picos
# - Sem Log Analytics pago acoplado (logs_destination = "none")
# =============================================================================

# Log Analytics Workspace dentro da cota gratuita (5 GB/mês grátis) com trava rígida
# de 0,1 GB/dia (máx. 3 GB/mês). Necessário para o Azure liberar Custom Domain + SSL grátis.
resource "azurerm_log_analytics_workspace" "main" {
  name                = "law-${local.name_prefix}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.1
  tags                = local.common_tags
}

resource "azurerm_container_app_environment" "main" {
  name                       = "cae-${local.name_prefix}"
  location                   = azurerm_resource_group.main.location
  resource_group_name        = azurerm_resource_group.main.name
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  tags                       = local.common_tags

  # Perfil Consumption padrão (100% Free Grant, US$ 0 ocioso e com suporte a Custom Domain + SSL grátis)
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

  secret {
    name  = "model-url"
    value = "${azurerm_storage_account.main.primary_blob_endpoint}${azurerm_storage_container.models.name}/${var.model_blob_name}${data.azurerm_storage_account_blob_container_sas.models_read.sas}"
  }

  template {
    min_replicas = 0
    max_replicas = var.max_replicas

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
        name        = "MODEL_URL"
        secret_name = "model-url"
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
    }
  }

  ingress {
    external_enabled = true
    target_port      = 8080
    transport        = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
}

resource "azurerm_container_app" "frontend" {
  name                         = "fishid-${var.environment}-web"
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = azurerm_resource_group.main.name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"
  tags                         = local.common_tags

  template {
    min_replicas = 0
    max_replicas = var.max_replicas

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
    }
  }

  ingress {
    external_enabled = true
    target_port      = 8080
    transport        = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
}
