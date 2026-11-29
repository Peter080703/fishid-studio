# =============================================================================
# Guardrail Financeiro + Kill-Switch Automático (~R$ 10 = US$ 2) + Alerta E-mail
#
# 100% dentro da camada gratuita:
#   - Azure Consumption Budget: grátis
#   - Azure Monitor Action Group (Email + Logic App): grátis
#   - Azure Logic App (Consumption): 4.000 ações grátis/mês (US$ 0 ocioso)
#
# Fluxo:
#   - 50% (US$ 1 / ~R$ 5)  -> Alerta no seu e-mail
#   - 80% (US$ 1,60)       -> Alerta no seu e-mail
#   - 100% (US$ 2 / ~R$ 10)-> Alerta no seu e-mail + Logic App PARA os 2 Container Apps!
# =============================================================================

resource "azurerm_logic_app_workflow" "kill_switch" {
  count               = var.enable_budget_kill_switch ? 1 : 0
  name                = "logic-${local.name_prefix}-killswitch"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags

  identity {
    type = "SystemAssigned"
  }
}

# Permissão restrita APENAS ao Resource Group deste projeto
resource "azurerm_role_assignment" "kill_switch_contributor" {
  count                = var.enable_budget_kill_switch ? 1 : 0
  scope                = azurerm_resource_group.main.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_logic_app_workflow.kill_switch[0].identity[0].principal_id
}

resource "azurerm_logic_app_trigger_http_request" "budget_trigger" {
  count        = var.enable_budget_kill_switch ? 1 : 0
  name         = "on-budget-exceeded"
  logic_app_id = azurerm_logic_app_workflow.kill_switch[0].id
  schema       = "{}"
}

resource "azurerm_logic_app_action_custom" "stop_backend" {
  count        = var.enable_budget_kill_switch ? 1 : 0
  name         = "stop-backend-container-app"
  logic_app_id = azurerm_logic_app_workflow.kill_switch[0].id

  body = jsonencode({
    type = "Http"
    inputs = {
      method = "POST"
      uri    = "https://management.azure.com${azurerm_container_app.backend.id}/stop?api-version=2024-03-01"
      authentication = {
        type     = "ManagedServiceIdentity"
        audience = "https://management.azure.com/"
      }
    }
  })

  depends_on = [azurerm_logic_app_trigger_http_request.budget_trigger]
}

resource "azurerm_logic_app_action_custom" "stop_frontend" {
  count        = var.enable_budget_kill_switch ? 1 : 0
  name         = "stop-frontend-container-app"
  logic_app_id = azurerm_logic_app_workflow.kill_switch[0].id

  body = jsonencode({
    type = "Http"
    inputs = {
      method = "POST"
      uri    = "https://management.azure.com${azurerm_container_app.frontend.id}/stop?api-version=2024-03-01"
      authentication = {
        type     = "ManagedServiceIdentity"
        audience = "https://management.azure.com/"
      }
    }
  })

  depends_on = [azurerm_logic_app_trigger_http_request.budget_trigger]
}

resource "azurerm_monitor_action_group" "budget_kill_switch" {
  count               = var.enable_budget_kill_switch ? 1 : 0
  name                = "ag-${local.name_prefix}-killswitch"
  resource_group_name = azurerm_resource_group.main.name
  short_name          = "fishidkill"
  tags                = local.common_tags

  email_receiver {
    name                    = "owner-alert"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }

  logic_app_receiver {
    name                    = "stop-container-apps"
    resource_id             = azurerm_logic_app_workflow.kill_switch[0].id
    callback_url            = azurerm_logic_app_trigger_http_request.budget_trigger[0].callback_url
    use_common_alert_schema = true
  }
}

resource "azurerm_consumption_budget_resource_group" "free_guard" {
  count             = var.enable_budget_kill_switch ? 1 : 0
  name              = "budget-${local.name_prefix}-guard"
  resource_group_id = azurerm_resource_group.main.id
  amount            = var.monthly_budget_usd
  time_grain        = "Monthly"

  time_period {
    start_date = formatdate("YYYY-MM-01'T'00:00:00Z", time_static.sas_start.rfc3339)
  }

  notification {
    enabled        = true
    threshold      = 50
    operator       = "GreaterThanOrEqualTo"
    threshold_type = "Actual"
    contact_emails = [var.alert_email]
  }

  notification {
    enabled        = true
    threshold      = 80
    operator       = "GreaterThanOrEqualTo"
    threshold_type = "Actual"
    contact_emails = [var.alert_email]
  }

  notification {
    enabled        = true
    threshold      = 100
    operator       = "GreaterThanOrEqualTo"
    threshold_type = "Actual"
    contact_emails = [var.alert_email]
    contact_groups = [azurerm_monitor_action_group.budget_kill_switch[0].id]
  }
}
