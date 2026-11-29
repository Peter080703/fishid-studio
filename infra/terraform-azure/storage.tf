# =============================================================================
# Resource Group + Azure Blob Storage Privado + User-Assigned Managed Identity
#
# Segurança (P0):
#   - Zero SAS persistente de 365 dias no Terraform state ou em secrets
#   - Backend autentica no Blob Storage via User-Assigned Managed Identity (Entra ID)
#   - Role `Storage Blob Data Reader` restrita APENAS ao container `models`
# =============================================================================

resource "azurerm_resource_group" "main" {
  name     = "rg-${local.name_prefix}"
  location = var.location
  tags     = local.common_tags
}

resource "random_string" "storage_suffix" {
  length  = 6
  upper   = false
  special = false
}

resource "azurerm_storage_account" "main" {
  name                            = "stfishid${random_string.storage_suffix.result}"
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = !var.disable_storage_shared_key
  tags                            = local.common_tags
}

resource "azurerm_storage_container" "models" {
  name                  = "models"
  storage_account_id    = azurerm_storage_account.main.id
  container_access_type = "private"
}

# Identidade gerenciada atribuída pelo usuário para provisionar RBAC antes do start do container
resource "azurerm_user_assigned_identity" "backend" {
  name                = "id-fishid-${var.environment}-api"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags
}

# Permissão de menor privilégio restrita exclusivamente ao container `models`
resource "azurerm_role_assignment" "backend_models_reader" {
  scope                = azurerm_storage_container.models.id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_user_assigned_identity.backend.principal_id
}

resource "time_static" "budget_anchor" {}
