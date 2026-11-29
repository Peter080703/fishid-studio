# =============================================================================
# Domínio Próprio + Certificado HTTPS Gerenciado (AzureRM >= 4.69.0)
#
# Pré-requisito ANTES de preencher `custom_domain`:
#   - Subdomínio (ex.: app.fishid.tech):
#       CNAME  app       -> <frontend_fqdn>
#       TXT    asuid.app -> <custom_domain_verification_id>
#   - Domínio raiz (ex.: fishid.tech):
#       A      @         -> <static_ip_address do environment>
#       TXT    asuid     -> <custom_domain_verification_id>
#
# Limitação conhecida: ambientes Express do Azure Container Apps retornam
# `ExpressCustomDomainsNotSupported`. Veja README.md para alternativas.
# =============================================================================

resource "azurerm_container_app_environment_managed_certificate" "frontend" {
  count                        = var.custom_domain != "" && var.enable_managed_certificate ? 1 : 0
  name                         = "mc-${replace(var.custom_domain, ".", "-")}"
  container_app_environment_id = azurerm_container_app_environment.main.id
  subject_name                 = var.custom_domain
  domain_control_validation    = var.domain_control_validation
  tags                         = local.common_tags
}

resource "azurerm_container_app_custom_domain" "frontend" {
  count                                    = var.custom_domain != "" ? 1 : 0
  name                                     = var.custom_domain
  container_app_id                         = azurerm_container_app.frontend.id
  certificate_binding_type                 = var.enable_managed_certificate ? "SniEnabled" : "Disabled"
  container_app_environment_certificate_id = var.enable_managed_certificate ? azurerm_container_app_environment_managed_certificate.frontend[0].id : null

  lifecycle {
    ignore_changes = [
      certificate_binding_type,
      container_app_environment_certificate_id,
    ]
  }
}
