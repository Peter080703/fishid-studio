# =============================================================================
# Outputs — URLs, Identidade, Storage e Dados DNS (ZERO segredos ou callbacks)
# =============================================================================

output "frontend_url" {
  description = "URL HTTPS pública do Frontend (Streamlit) no Azure Container Apps."
  value       = "https://${azurerm_container_app.frontend.ingress[0].fqdn}"
}

output "backend_internal_fqdn" {
  description = "FQDN exclusivamente INTERNO da API Backend (acessível apenas pelo Frontend no mesmo Container App Environment; NÃO exposto à internet)."
  value       = azurerm_container_app.backend.ingress[0].fqdn
}

output "frontend_fqdn" {
  description = "Alvo CNAME para apontar subdomínio (ex.: app.fishid.tech) na zona DNS."
  value       = azurerm_container_app.frontend.ingress[0].fqdn
}

output "custom_domain_url" {
  description = "URL HTTPS do domínio customizado (quando custom_domain estiver configurado)."
  value       = var.custom_domain != "" ? "https://${var.custom_domain}" : null
}

output "custom_domain_verification_id" {
  description = "Valor do registro TXT `asuid` exigido pelo Azure para validar propriedade do domínio."
  value       = nonsensitive(azurerm_container_app.frontend.custom_domain_verification_id)
}

output "storage_account_name" {
  description = "Nome da Storage Account privada onde o modelo Keras é armazenado."
  value       = azurerm_storage_account.main.name
}

output "models_container_name" {
  description = "Nome do container Blob privado do modelo."
  value       = azurerm_storage_container.models.name
}

output "backend_managed_identity_client_id" {
  description = "Client ID da User-Assigned Managed Identity usada pelo backend para leitura do modelo no Blob Storage."
  value       = azurerm_user_assigned_identity.backend.client_id
}

output "budget_kill_switch_configured" {
  description = "Indica se os recursos do budget e kill-switch estão habilitados na configuração Terraform (não comprova execução em runtime; execute o teste controlado descrito no README)."
  value       = var.enable_budget_kill_switch
}

output "nightly_shutdown_schedule" {
  description = "Horário diário configurado para desligamento automático dos Container Apps (horário de Brasília)."
  value       = var.enable_nightly_shutdown ? format("%02d:00 BRT (E. South America Standard Time)", var.nightly_shutdown_hour_brt) : "disabled"
}

output "morning_startup_schedule" {
  description = "Horário diário configurado para religamento automático dos Container Apps (horário de Brasília)."
  value       = var.enable_morning_startup ? format("%02d:00 BRT (E. South America Standard Time)", var.morning_startup_hour_brt) : "disabled"
}
