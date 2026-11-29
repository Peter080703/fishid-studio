# =============================================================================
# Desligamento Automático Noturno (22h00 BRT) e Religamento Matinal (08h00 BRT)
#
# - Logic Apps Consumption (cota gratuita de 4.000 ações/mês; 4 ações/dia = ~120/mês = R$ 0,00)
# - Para frontend e backend às 22h00 BRT via `/stop?api-version=2024-03-01`
# - Religa o ingress às 08h00 BRT via `/start?api-version=2024-03-01`
#   (com min_replicas = 0, permanece em 0 réplicas e R$ 0,00 até haver acesso real)
# =============================================================================

resource "azurerm_logic_app_workflow" "nightly_shutdown" {
  count               = var.enable_nightly_shutdown ? 1 : 0
  name                = "logic-${local.name_prefix}-nightly-stop"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_role_assignment" "nightly_shutdown_stopper" {
  count                = var.enable_nightly_shutdown ? 1 : 0
  scope                = azurerm_resource_group.main.id
  role_definition_id   = var.use_custom_kill_switch_role ? azurerm_role_definition.container_app_stopper[0].role_definition_resource_id : null
  role_definition_name = var.use_custom_kill_switch_role ? null : "Contributor"
  principal_id         = azurerm_logic_app_workflow.nightly_shutdown[0].identity[0].principal_id
}

resource "azurerm_logic_app_trigger_recurrence" "nightly_22h" {
  count        = var.enable_nightly_shutdown ? 1 : 0
  name         = "nightly-shutdown-schedule"
  logic_app_id = azurerm_logic_app_workflow.nightly_shutdown[0].id
  frequency    = "Day"
  interval     = 1
  time_zone    = "E. South America Standard Time"

  schedule {
    at_these_hours   = [var.nightly_shutdown_hour_brt]
    at_these_minutes = [0]
  }
}

resource "azurerm_logic_app_action_custom" "nightly_stop_frontend" {
  count        = var.enable_nightly_shutdown ? 1 : 0
  name         = "stop-frontend-nightly"
  logic_app_id = azurerm_logic_app_workflow.nightly_shutdown[0].id

  body = jsonencode({
    type     = "Http"
    runAfter = {}
    inputs = {
      method = "POST"
      uri    = "https://management.azure.com${azurerm_container_app.frontend.id}/stop?api-version=2024-03-01"
      authentication = {
        type     = "ManagedServiceIdentity"
        audience = "https://management.azure.com/"
      }
      retryPolicy = {
        type     = "fixed"
        count    = 3
        interval = "PT10S"
      }
    }
  })

  depends_on = [azurerm_logic_app_trigger_recurrence.nightly_22h]
}

resource "azurerm_logic_app_action_custom" "nightly_stop_backend" {
  count        = var.enable_nightly_shutdown ? 1 : 0
  name         = "stop-backend-nightly"
  logic_app_id = azurerm_logic_app_workflow.nightly_shutdown[0].id

  body = jsonencode({
    type     = "Http"
    runAfter = {}
    inputs = {
      method = "POST"
      uri    = "https://management.azure.com${azurerm_container_app.backend.id}/stop?api-version=2024-03-01"
      authentication = {
        type     = "ManagedServiceIdentity"
        audience = "https://management.azure.com/"
      }
      retryPolicy = {
        type     = "fixed"
        count    = 3
        interval = "PT10S"
      }
    }
  })

  depends_on = [azurerm_logic_app_trigger_recurrence.nightly_22h]
}

# =============================================================================
# Religamento Automático Matinal (08h00 BRT todos os dias)
# =============================================================================

resource "azurerm_logic_app_workflow" "morning_startup" {
  count               = var.enable_morning_startup ? 1 : 0
  name                = "logic-${local.name_prefix}-morning-start"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_role_definition" "container_app_starter" {
  count       = var.enable_morning_startup && var.use_custom_kill_switch_role ? 1 : 0
  name        = "FishID Container Apps Starter (${local.name_prefix})"
  scope       = azurerm_resource_group.main.id
  description = "Permissão mínima para ler e iniciar Azure Container Apps no Resource Group do FishID Studio."

  permissions {
    actions = [
      "Microsoft.App/containerApps/read",
      "Microsoft.App/containerApps/start/action",
    ]
    not_actions = []
  }

  assignable_scopes = [azurerm_resource_group.main.id]
}

resource "azurerm_role_assignment" "morning_startup_starter" {
  count                = var.enable_morning_startup ? 1 : 0
  scope                = azurerm_resource_group.main.id
  role_definition_id   = var.use_custom_kill_switch_role ? azurerm_role_definition.container_app_starter[0].role_definition_resource_id : null
  role_definition_name = var.use_custom_kill_switch_role ? null : "Contributor"
  principal_id         = azurerm_logic_app_workflow.morning_startup[0].identity[0].principal_id
}

resource "azurerm_logic_app_trigger_recurrence" "morning_08h" {
  count        = var.enable_morning_startup ? 1 : 0
  name         = "morning-startup-schedule"
  logic_app_id = azurerm_logic_app_workflow.morning_startup[0].id
  frequency    = "Day"
  interval     = 1
  time_zone    = "E. South America Standard Time"

  schedule {
    at_these_hours   = [var.morning_startup_hour_brt]
    at_these_minutes = [0]
  }
}

resource "azurerm_logic_app_action_custom" "morning_start_frontend" {
  count        = var.enable_morning_startup ? 1 : 0
  name         = "start-frontend-morning"
  logic_app_id = azurerm_logic_app_workflow.morning_startup[0].id

  body = jsonencode({
    type     = "Http"
    runAfter = {}
    inputs = {
      method = "POST"
      uri    = "https://management.azure.com${azurerm_container_app.frontend.id}/start?api-version=2024-03-01"
      authentication = {
        type     = "ManagedServiceIdentity"
        audience = "https://management.azure.com/"
      }
      retryPolicy = {
        type     = "fixed"
        count    = 3
        interval = "PT10S"
      }
    }
  })

  depends_on = [azurerm_logic_app_trigger_recurrence.morning_08h]
}

resource "azurerm_logic_app_action_custom" "morning_start_backend" {
  count        = var.enable_morning_startup ? 1 : 0
  name         = "start-backend-morning"
  logic_app_id = azurerm_logic_app_workflow.morning_startup[0].id

  body = jsonencode({
    type     = "Http"
    runAfter = {}
    inputs = {
      method = "POST"
      uri    = "https://management.azure.com${azurerm_container_app.backend.id}/start?api-version=2024-03-01"
      authentication = {
        type     = "ManagedServiceIdentity"
        audience = "https://management.azure.com/"
      }
      retryPolicy = {
        type     = "fixed"
        count    = 3
        interval = "PT10S"
      }
    }
  })

  depends_on = [azurerm_logic_app_trigger_recurrence.morning_08h]
}
