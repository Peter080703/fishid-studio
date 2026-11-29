# =============================================================================
# Armazenamento — Artifact Registry (Docker) + Cloud Storage (Fotos Coletadas)
# =============================================================================

# Repositório Docker no Artifact Registry (0,5 GB grátis/mês no Always Free).
# As políticas de limpeza removem imagens antigas automaticamente para evitar
# acúmulo de armazenamento.
resource "google_artifact_registry_repository" "docker" {
  location      = var.region
  repository_id = local.name_prefix
  description   = "Imagens Docker do FishID Studio (${var.environment}) — gerenciado via Terraform"
  format        = "DOCKER"
  labels        = local.common_labels

  cleanup_policies {
    id     = "delete-untagged"
    action = "DELETE"
    condition {
      tag_state  = "UNTAGGED"
      older_than = "86400s" # 24 horas
    }
  }

  cleanup_policies {
    id     = "keep-latest-2"
    action = "KEEP"
    most_recent_versions {
      keep_count = 2
    }
  }

  depends_on = [google_project_service.required]
}

# Bucket GCS para fotos contribuídas pela comunidade (5 GB grátis/mês em
# região única us-central1 / us-east1 / us-west1 no Always Free Tier).
resource "google_storage_bucket" "collected_data" {
  name                        = local.collected_bucket_name
  location                    = upper(var.region)
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = var.environment != "prod"
  labels                      = local.common_labels

  versioning {
    enabled = false
  }

  depends_on = [google_project_service.required]
}
