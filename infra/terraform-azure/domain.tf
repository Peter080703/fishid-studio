# =============================================================================
# Domínio Próprio no Azure Container Apps (R$ 0 — Certificado HTTPS gerenciado)
#
# Como ativar seu domínio `fishid.tech` (Namify):
#   1. Faça o primeiro deploy com `custom_domain = ""`
#   2. Rode `terraform output` para pegar:
#      - `custom_domain_verification_id` -> crie registro TXT `asuid.app` (ou `asuid`)
#      - `frontend_fqdn`                 -> crie registro CNAME `app` -> <frontend_fqdn>
#   3. Preencha `custom_domain = "app.fishid.tech"` (ou `"fishid.tech"`) no
#      terraform.tfvars local e rode `terraform apply`.
# =============================================================================

resource "azurerm_container_app_custom_domain" "frontend" {
  count                    = var.custom_domain != "" ? 1 : 0
  name                     = var.custom_domain
  container_app_id         = azurerm_container_app.frontend.id
  certificate_binding_type = "Disabled"
}
