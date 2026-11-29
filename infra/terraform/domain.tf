# =============================================================================
# Domínio Customizado no Cloud Run (R$ 0 — SSL/HTTPS gerenciado pelo Google)
#
# Ativado automaticamente quando `custom_domain` é preenchido no terraform.tfvars
# (ex.: "fishid.studio" ou "app.fishidstudio.me").
#
# Pré-requisito único do Google Cloud:
#   Antes do apply com custom_domain, verifique a propriedade do domínio no
#   Google Search Console (https://search.google.com/search-console) com a mesma
#   conta autenticada no gcloud.
# =============================================================================

resource "google_cloud_run_domain_mapping" "frontend" {
  count    = var.custom_domain != "" ? 1 : 0
  location = var.region
  name     = var.custom_domain

  metadata {
    namespace = var.project_id
    labels    = local.common_labels
  }

  spec {
    route_name = google_cloud_run_v2_service.frontend.name
  }

  depends_on = [
    google_project_service.required,
    google_cloud_run_v2_service.frontend,
  ]
}
