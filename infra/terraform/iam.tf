# =============================================================================
# Identidades e Permissões (Princípio do Menor Privilégio — Zero Chaves JSON)
# =============================================================================

# Service Account exclusiva para o Backend (API FastAPI + Keras).
# Autentica no GCS nativamente via Application Default Credentials (ADC),
# sem precisar gerar ou armazenar arquivos JSON de chave privada.
resource "google_service_account" "backend" {
  account_id   = "${local.name_prefix}-backend"
  display_name = "FishID Studio Backend (${var.environment})"
  description  = "Identidade de menor privilégio para o serviço Cloud Run do backend FishID Studio."

  depends_on = [google_project_service.required]
}

# Service Account exclusiva para o Frontend (Streamlit).
# Não recebe nenhuma permissão de storage — comunica-se apenas via HTTPS com o backend.
resource "google_service_account" "frontend" {
  account_id   = "${local.name_prefix}-frontend"
  display_name = "FishID Studio Frontend (${var.environment})"
  description  = "Identidade de menor privilégio para o serviço Cloud Run do frontend FishID Studio."

  depends_on = [google_project_service.required]
}

# Permissão restrita APENAS ao bucket de coleta (não ao projeto inteiro).
resource "google_storage_bucket_iam_member" "backend_bucket_writer" {
  bucket = google_storage_bucket.collected_data.name
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${google_service_account.backend.email}"
}
