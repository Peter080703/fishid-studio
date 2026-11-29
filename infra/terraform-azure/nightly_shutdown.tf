# =============================================================================
# Desligamento Automático Noturno (22h00 BRT todos os dias)
#
# - Logic App Consumption (cota gratuita de 4.000 ações/mês; 2 ações/dia = ~60/mês = R$ 0,00)
# - Para frontend e backend via endpoint ARM oficial `/stop?api-version=2024-03-01`
# - Garante custo R$ 0,00 durante toda a madrugada mesmo contra bots ou abas esquecidas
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
