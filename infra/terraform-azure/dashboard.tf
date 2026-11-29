# =============================================================================
# Painel Unificado no Portal do Azure (100% Gratuito)
#
# Tiles incluídos (métricas nativas do Azure Monitor + Cost Management):
#   0. Links Rápidos e Resumo Operacional
#   1. Mapa de Recursos do Resource Group
#   2. Status ON / Standby em tempo real (métrica `Replicas`: 1 = ON, 0 = Standby)
#   3. Requisições HTTP (`Requests`) no Frontend e Backend
#   4. Consumo de Memória (`MemoryWorkingSetBytes`) no Frontend e Backend
#   5. Custo Atual Acumulado no Mês por Recurso (Cost Analysis)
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
          # 0. Controle Central e Links Rápidos
          "0" = {
            position = { x = 0, y = 0, colSpan = 6, rowSpan = 3 }
            metadata = {
              inputs = []
              type   = "Extension/HubsExtension/PartType/MarkdownPart"
              settings = {
                content = {
                  settings = {
                    title    = "FishID Studio — Controle Central"
                    subtitle = "Ambiente ${var.environment} (${var.location})"
                    content  = <<-EOT
                      - **Site Público:** https://fishid.tech
                      - **URL Direta Azure:** https://${azurerm_container_app.frontend.ingress[0].fqdn}
                      - **Backend API:** Privado (`external_enabled = false`)
                      - **Orçamento / Kill-Switch:** US$ ${var.monthly_budget_usd}/mês ([Ver Budgets](https://portal.azure.com/#resource${azurerm_resource_group.main.id}/budgets))
                      - **Custos Detalhados:** [Abrir Cost Analysis](https://portal.azure.com/#resource${azurerm_resource_group.main.id}/costanalysis) · [Saldo US$ 100 Estudante](https://portal.azure.com/#blade/Microsoft_Azure_Education/EducationMenuBlade/overview)
                    EOT
                  }
                }
              }
            }
          }

          # 1. Todos os Recursos do Projeto
          "1" = {
            position = { x = 6, y = 0, colSpan = 6, rowSpan = 3 }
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

          # 2. Status ON (1) vs Standby (0) — Métrica nativa `Replicas`
          "2" = {
            position = { x = 0, y = 3, colSpan = 6, rowSpan = 4 }
            metadata = {
              inputs = [
                {
                  name = "options"
                  value = {
                    chart = {
                      metrics = [
                        {
                          resourceMetadata = { id = azurerm_container_app.frontend.id }
                          name             = "Replicas"
                          aggregationType  = 3 # Max (1 = ON, 0 = Standby)
                          namespace        = "Microsoft.App/containerApps"
                          metricVisualization = {
                            displayName = "Frontend (1=ON, 0=Standby)"
                          }
                        },
                        {
                          resourceMetadata = { id = azurerm_container_app.backend.id }
                          name             = "Replicas"
                          aggregationType  = 3
                          namespace        = "Microsoft.App/containerApps"
                          metricVisualization = {
                            displayName = "Backend API (1=ON, 0=Standby)"
                          }
                        }
                      ]
                      title             = "Status dos Containers (1 = ON | 0 = Standby)"
                      titleKind         = 2
                      visualization     = { chartType = 2 }
                      timespan          = { relative = { duration = 86400000 } }
                      granularity       = "PT5M"
                      grouping          = { dimension = "" }
                      disableBrush      = false
                      showLegend        = true
                      yAxis             = { min = 0, max = 2 }
                    }
                  }
                }
              ]
              type = "Extension/Microsoft_Azure_Monitoring/PartType/MetricsChartPart"
            }
          }

          # 3. Requisições HTTP (`Requests`)
          "3" = {
            position = { x = 6, y = 3, colSpan = 6, rowSpan = 4 }
            metadata = {
              inputs = [
                {
                  name = "options"
                  value = {
                    chart = {
                      metrics = [
                        {
                          resourceMetadata = { id = azurerm_container_app.frontend.id }
                          name             = "Requests"
                          aggregationType  = 1 # Total
                          namespace        = "Microsoft.App/containerApps"
                          metricVisualization = {
                            displayName = "Frontend — Requisições"
                          }
                        },
                        {
                          resourceMetadata = { id = azurerm_container_app.backend.id }
                          name             = "Requests"
                          aggregationType  = 1
                          namespace        = "Microsoft.App/containerApps"
                          metricVisualization = {
                            displayName = "Backend API — Requisições"
                          }
                        }
                      ]
                      title         = "Acessos / Requisições HTTP (Últimas 24h)"
                      titleKind     = 2
                      visualization = { chartType = 3 }
                      timespan      = { relative = { duration = 86400000 } }
                      granularity   = "PT15M"
                      showLegend    = true
                    }
                  }
                }
              ]
              type = "Extension/Microsoft_Azure_Monitoring/PartType/MetricsChartPart"
            }
          }

          # 4. Consumo de Memória (`MemoryWorkingSetBytes`)
          "4" = {
            position = { x = 0, y = 7, colSpan = 6, rowSpan = 4 }
            metadata = {
              inputs = [
                {
                  name = "options"
                  value = {
                    chart = {
                      metrics = [
                        {
                          resourceMetadata = { id = azurerm_container_app.frontend.id }
                          name             = "MemoryWorkingSetBytes"
                          aggregationType  = 4 # Avg
                          namespace        = "Microsoft.App/containerApps"
                          metricVisualization = {
                            displayName = "Frontend RAM"
                          }
                        },
                        {
                          resourceMetadata = { id = azurerm_container_app.backend.id }
                          name             = "MemoryWorkingSetBytes"
                          aggregationType  = 4
                          namespace        = "Microsoft.App/containerApps"
                          metricVisualization = {
                            displayName = "Backend RAM (Keras)"
                          }
                        }
                      ]
                      title         = "Consumo de Memória RAM (Últimas 24h)"
                      titleKind     = 2
                      visualization = { chartType = 2 }
                      timespan      = { relative = { duration = 86400000 } }
                      granularity   = "PT5M"
                      showLegend    = true
                    }
                  }
                }
              ]
              type = "Extension/Microsoft_Azure_Monitoring/PartType/MetricsChartPart"
            }
          }

          # 5. Custo Atual Acumulado no Mês por Serviço (Cost Analysis)
          "5" = {
            position = { x = 6, y = 7, colSpan = 6, rowSpan = 4 }
            metadata = {
              inputs = [
                {
                  name  = "scope"
                  value = azurerm_resource_group.main.id
                },
                {
                  name  = "view"
                  value = "CostByResource"
                },
                {
                  name  = "currency"
                  value = "USD"
                }
              ]
              type = "Extension/Microsoft_Azure_CostManagement/PartType/CostAnalysisPinPart"
              settings = {
                content = {
                  settings = {
                    scope       = azurerm_resource_group.main.id
                    displayName = "Custo Atual do Mês por Recurso (FishID Studio)"
                    timeframe   = "MonthToDate"
                    granularity = "Accumulated"
                    chart       = "Table"
                    grouping    = "ResourceId"
                  }
                }
              }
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
