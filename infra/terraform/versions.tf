terraform {
  required_version = ">= 1.6.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }

  # Por padrão, o state fica local (terraform.tfstate — ignorado no .gitignore).
  # Para uso em equipe no futuro, você pode habilitar o backend remoto no GCS:
  #
  # backend "gcs" {
  #   bucket = "SEU-BUCKET-DE-TFSTATE"
  #   prefix = "fishid-studio/staging"
  # }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
