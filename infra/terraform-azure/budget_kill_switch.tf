# =============================================================================
# Guardrail Financeiro + Kill-Switch Automático (Budget + Action Group + Logic App)
#
# Arquitetura validada na documentação oficial Azure ARM:
#   - Endpoint oficial: POST .../providers/Microsoft.App/containerApps/{name}/stop?api-version=2024-03-01
#     (impede que novas requisições reativem o container — diferente de scale-to-zero)
#   - RBAC de menor privilégio: role customizada contendo APENAS `read` e `stop/action`
#     em `Microsoft.App/containerApps` no escopo do Resource Group
#   - Execução independente: `stop_backend` e `stop_frontend` executam com `runAfter = {}`
#     e retry fixo (3 tentativas, 10s), de modo que a falha de uma não bloqueia a outra
#   - Alertas antecipados: 50% (real), 80% (real), 100% (previsto) e 100% (real -> kill-switch)
#
# Observação FinOps: o orçamento mensal é um gatilho de alerta/mitigação, NÃO um teto
# rígido absoluto (há atraso de contabilização no Azure Cost Management e outros recursos
# como Storage/Logs podem continuar gerando cobrança se excederem franquias).
# =============================================================================

locals {
  effective_budget_start_date = var.budget_start_date != "" ? var.budget_start_date : formatdate("YYYY-MM-01'T'00:00:00Z", time_static.budget_anchor.rfc3339)
}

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

# Role RBAC customizada de menor privilégio (somente read + stop em Container Apps)
resource "azurerm_role_definition" "container_app_stopper" {
  count       = (var.enable_budget_kill_switch || var.enable_nightly_shutdown) && var.use_custom_kill_switch_role ? 1 : 0
  name        = "FishID Container Apps Stopper (${local.name_prefix})"
  scope       = azurerm_resource_group.main.id
  description = "Permissão mínima para ler e parar Azure Container Apps no Resource Group do FishID Studio."

  permissions {
    actions = [
      "Microsoft.App/containerApps/read",
      "Microsoft.App/containerApps/stop/action",
    ]
    not_actions = []
  }

  assignable_scopes = [azurerm_resource_group.main.id]
}

resource "azurerm_role_assignment" "kill_switch_stopper" {
  count                = var.enable_budget_kill_switch ? 1 : 0
  scope                = azurerm_resource_group.main.id
  role_definition_id   = var.use_custom_kill_switch_role ? azurerm_role_definition.container_app_stopper[0].role_definition_resource_id : null
  role_definition_name = var.use_custom_kill_switch_role ? null : "Contributor"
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

  depends_on = [azurerm_logic_app_trigger_http_request.budget_trigger]
}

resource "azurerm_logic_app_action_custom" "stop_frontend" {
  count        = var.enable_budget_kill_switch ? 1 : 0
  name         = "stop-frontend-container-app"
  logic_app_id = azurerm_logic_app_workflow.kill_switch[0].id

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
    start_date = local.effective_budget_start_date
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
    threshold_type = "Forecasted"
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
