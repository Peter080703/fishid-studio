# =============================================================================
# Outputs — URLs e referências úteis após o apply
# =============================================================================

output "frontend_url" {
  description = "URL HTTPS pública do Frontend (Streamlit) para testar antes de configurar um domínio próprio."
  value       = google_cloud_run_v2_service.frontend.uri
}

output "backend_url" {
  description = "URL HTTPS da API Backend (FastAPI + Keras)."
  value       = google_cloud_run_v2_service.backend.uri
}

output "artifact_registry_url" {
  description = "URL base do Artifact Registry para fazer push das imagens Docker."
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.docker.repository_id}"
}

output "storage_bucket_name" {
  description = "Nome do bucket GCS privado onde as fotos coletadas são armazenadas."
  value       = google_storage_bucket.collected_data.name
}

output "backend_service_account_email" {
  description = "Service Account de menor privilégio usada pelo backend."
  value       = google_service_account.backend.email
}

output "model_gcs_uri" {
  description = "Destino GCS onde você deve subir o modelo.keras (fica dentro dos 5 GB grátis do GCS)."
  value       = "gs://${google_storage_bucket.collected_data.name}/${var.model_gcs_object}"
}

output "budget_kill_switch_active" {
  description = "Indica se o kill-switch automático de orçamento está provisionado."
  value       = nonsensitive(local.kill_switch_enabled)
}

output "custom_domain_url" {
  description = "URL HTTPS final com seu domínio próprio (quando custom_domain estiver preenchido)."
  value       = var.custom_domain != "" ? "https://${var.custom_domain}" : null
}

output "custom_domain_dns_records" {
  description = "Registros DNS (CNAME/A/AAAA) que o Google exige configurar no painel do registrador (Name.com, Namecheap ou .TECH)."
  value = var.custom_domain != "" ? [
    for r in google_cloud_run_domain_mapping.frontend[0].status[0].resource_records : {
      type   = r.type
      name   = r.name
      rrdata = r.rrdata
    }
  ] : []
}
