# =============================================================================
# Serviços Serverless — Google Cloud Run v2 (Always Free Tier)
#
# - Escala automaticamente para 0 instâncias quando ninguém está usando ($0 ocioso)
# - cpu_idle = true (cobrança baseada apenas em requisições ativas)
# - URL HTTPS automática fornecida pelo Google para testar antes do domínio próprio
# =============================================================================

resource "google_cloud_run_v2_service" "backend" {
  name     = "${local.name_prefix}-backend"
  location = var.region
  ingress  = "INGRESS_TRAFFIC_ALL"
  labels   = local.common_labels

  deletion_protection = var.environment == "prod"

  template {
    service_account = google_service_account.backend.email
    timeout         = "120s"

    scaling {
      min_instance_count = 0
      max_instance_count = var.max_instances
    }

    containers {
      image = local.backend_image_uri

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = var.backend_cpu
          memory = var.backend_memory
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }

      env {
        name  = "MODEL_PATH"
        value = var.model_path
      }
      env {
        name  = "MODEL_GCS_URI"
        value = "gs://${google_storage_bucket.collected_data.name}/${var.model_gcs_object}"
      }
      env {
        name  = "NORMALIZE_DIV_255"
        value = tostring(var.normalize_div_255)
      }
      env {
        name  = "PRESERVE_ASPECT_RATIO"
        value = tostring(var.preserve_aspect_ratio)
      }
      env {
        name  = "STORAGE_BACKEND"
        value = "gcs"
      }
      env {
        name  = "STORAGE_BUCKET"
        value = google_storage_bucket.collected_data.name
      }
      env {
        name  = "STORAGE_PREFIX"
        value = var.storage_prefix
      }
      env {
        name  = "GCS_PROJECT_ID"
        value = var.project_id
      }

      startup_probe {
        initial_delay_seconds = 5
        timeout_seconds       = 5
        period_seconds        = 10
        failure_threshold     = 12
        tcp_socket {
          port = 8080
        }
      }
    }
  }

  depends_on = [
    google_project_service.required,
    google_storage_bucket_iam_member.backend_bucket_writer,
  ]
}

resource "google_cloud_run_v2_service" "frontend" {
  name     = "${local.name_prefix}-frontend"
  location = var.region
  ingress  = "INGRESS_TRAFFIC_ALL"
  labels   = local.common_labels

  deletion_protection = var.environment == "prod"

  template {
    service_account  = google_service_account.frontend.email
    session_affinity = true # Essencial para WebSockets do Streamlit no Cloud Run
    timeout          = "300s"

    scaling {
      min_instance_count = 0
      max_instance_count = var.max_instances
    }

    containers {
      image = local.frontend_image_uri

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = var.frontend_cpu
          memory = var.frontend_memory
        }
        cpu_idle = true
      }

      env {
        name  = "BACKEND_URL"
        value = google_cloud_run_v2_service.backend.uri
      }
      env {
        name  = "GITHUB_URL"
        value = var.github_url
      }
      env {
        name  = "CONTACT_EMAIL"
        value = var.contact_email
      }
      env {
        name  = "CONTACT_URL"
        value = "mailto:${var.contact_email}"
      }
      env {
        name  = "COAUTHOR_NAME"
        value = var.coauthor_name
      }

      startup_probe {
        initial_delay_seconds = 5
        timeout_seconds       = 5
        period_seconds        = 10
        failure_threshold     = 10
        tcp_socket {
          port = 8080
        }
      }
    }
  }

  depends_on = [
    google_project_service.required,
    google_cloud_run_v2_service.backend,
  ]
}

# Acesso público HTTPS (ativado por padrão para testes antes de comprar domínio)
resource "google_cloud_run_v2_service_iam_member" "frontend_public" {
  count    = var.allow_public_access ? 1 : 0
  location = google_cloud_run_v2_service.frontend.location
  name     = google_cloud_run_v2_service.frontend.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "backend_public" {
  count    = var.allow_public_access ? 1 : 0
  location = google_cloud_run_v2_service.backend.location
  name     = google_cloud_run_v2_service.backend.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}
