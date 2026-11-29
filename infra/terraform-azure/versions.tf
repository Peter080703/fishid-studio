terraform {
  required_version = ">= 1.6.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.69.0, < 5.0.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.12"
    }
  }

  # Por padrão o state fica local (bloqueado no .gitignore).
  # Para produção/equipe, recomenda-se migrar para backend remoto em um
  # Resource Group SEPARADO com autenticação Entra ID (sem chaves) e lease locking:
  #
  # backend "azurerm" {
  #   resource_group_name  = "rg-fishid-tfstate"
  #   storage_account_name = "stfishidtfstateXXXXXX"
  #   container_name       = "tfstate"
  #   key                  = "fishid-studio-staging.terraform.tfstate"
  #   use_azuread_auth     = true
  # }
}

provider "azurerm" {
  subscription_id = var.subscription_id

  features {
    resource_group {
      # Proteção contra exclusão acidental de recursos não gerenciados no Resource Group.
      prevent_deletion_if_contains_resources = true
    }
  }
}
