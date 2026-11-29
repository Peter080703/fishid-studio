locals {
  name_prefix = "${var.app_name}-${var.environment}"

  common_tags = {
    managed_by  = "terraform"
    project     = var.app_name
    environment = var.environment
    cost_tier   = "free-grant"
  }

  # Imagem oficial da Microsoft usada apenas no bootstrap inicial antes do push real
  placeholder_image = "mcr.microsoft.com/k8se/quickstart:latest"

  backend_image_uri  = var.backend_image != "" ? var.backend_image : local.placeholder_image
  frontend_image_uri = var.frontend_image != "" ? var.frontend_image : local.placeholder_image
}
