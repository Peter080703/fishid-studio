# =============================================================================
# Painel Unificado no Portal do Azure (100% Gratuito)
#
# Reúne em uma única tela todos os recursos do FishID Studio (Frontend, Backend,
# Storage, Kill-Switch, Log Analytics e links diretos de Custos e Orçamento).
# =============================================================================

resource "azurerm_portal_dashboard" "fishid" {
  name                = "dash-${local.name_prefix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  tags = merge(local.common_tags, {
    hidden-title = "FishID Studio (${var.environment}) — Painel Unificado"
  })

  dashboard_properties = jsonencode({
    lenses = {
      "0" = {
        order = 0
        parts = {
          "0" = {
            position = { x = 0, y = 0, colSpan = 6, rowSpan = 4 }
            metadata = {
              inputs = []
              type   = "Extension/HubsExtension/PartType/MarkdownPart"
              settings = {
                content = {
                  settings = {
                    title    = "FishID Studio — Controle Central"
                    subtitle = "Ambiente ${var.environment} (${var.location})"
                    content  = <<-EOT
                      ### Links Rápidos
                      - **Aplicação Pública:** https://${azurerm_container_app.frontend.ingress[0].fqdn}
                      - **Domínio:** https://fishid.tech
                      - **Custos do Projeto:** [Cost Analysis](https://portal.azure.com/#resource${azurerm_resource_group.main.id}/costanalysis)
                      - **Orçamento / Alertas (US$ ${var.monthly_budget_usd}):** [Budgets](https://portal.azure.com/#resource${azurerm_resource_group.main.id}/budgets)
                      - **Créditos Estudantis:** [Azure Education Hub](https://portal.azure.com/#blade/Microsoft_Azure_Education/EducationMenuBlade/overview)
                      - **API Backend:** Privada (acessível apenas pelo Frontend)
                    EOT
                  }
                }
              }
            }
          }
          "1" = {
            position = { x = 6, y = 0, colSpan = 6, rowSpan = 4 }
            metadata = {
              inputs = [
                {
                  name  = "resourceGroup"
                  value = azurerm_resource_group.main.name
                },
                {
                  name  = "subscriptionId"
                  value = var.subscription_id
                }
              ]
              type = "Extension/HubsExtension/PartType/ResourceGroupMapPinnedPart"
            }
          }
        }
      }
    }
    metadata = {
      model = {
        timeRange = {
          value = {
            relative = {
              duration = 24
              timeUnit = 1
            }
          }
          type = "MsPortalFx.Composition.Configuration.ValueTypes.TimeRange"
        }
      }
    }
  })
}
