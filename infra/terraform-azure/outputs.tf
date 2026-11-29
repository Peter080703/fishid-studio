# =============================================================================
# Outputs — URLs, Storage e Dados DNS para ligar `fishid.tech`
# =============================================================================

output "frontend_url" {
  description = "URL HTTPS pública gratuita do Frontend (Streamlit) no Azure Container Apps."
  value       = "https://${azurerm_container_app.frontend.ingress[0].fqdn}"
}

output "backend_url" {
  description = "URL HTTPS da API Backend (FastAPI + Keras)."
  value       = "https://${azurerm_container_app.backend.ingress[0].fqdn}"
}

output "frontend_fqdn" {
  description = "Alvo CNAME para apontar seu domínio (ex.: app.fishid.tech) na aba DNS da Namify."
  value       = azurerm_container_app.frontend.ingress[0].fqdn
}

output "custom_domain_verification_id" {
  description = "Valor do registro TXT `asuid` exigido pelo Azure para validar o domínio `fishid.tech` na Namify."
  value       = nonsensitive(azurerm_container_app.frontend.custom_domain_verification_id)
}

output "storage_account_name" {
  description = "Nome da Storage Account onde você sobe o `modelo.keras`."
  value       = azurerm_storage_account.main.name
}

output "models_container_name" {
  description = "Nome do container Blob privado do modelo."
  value       = azurerm_storage_container.models.name
}

output "budget_kill_switch_active" {
  description = "Indica se o alerta por e-mail + Kill-Switch automático (US$ 2 ≈ R$ 10) está ativo."
  value       = var.enable_budget_kill_switch
}
