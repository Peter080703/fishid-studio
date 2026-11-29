locals {
  name_prefix = "${var.app_name}-${var.environment}"

  common_labels = {
    managed_by  = "terraform"
    project     = var.app_name
    environment = var.environment
    cost_tier   = "always-free"
  }

  # Nome globalmente único para o bucket GCS (usa project_id para evitar colisões)
  collected_bucket_name = "${var.project_id}-${local.name_prefix}-collected"

  # Imagem placeholder oficial do Cloud Run usada apenas no primeiro apply (bootstrap)
  placeholder_image = "us-docker.pkg.dev/cloudrun/container/hello"

  backend_image_uri  = var.backend_image != "" ? var.backend_image : local.placeholder_image
  frontend_image_uri = var.frontend_image != "" ? var.frontend_image : local.placeholder_image
}
