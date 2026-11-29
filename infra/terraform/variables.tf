# =============================================================================
# Variáveis da Infraestrutura — FishID Studio (Google Cloud Always Free Tier)
# =============================================================================

variable "project_id" {
  description = "ID do projeto no Google Cloud Platform (ex: fishid-studio-123456)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id deve ser um ID de projeto GCP válido (6 a 30 caracteres: letras minúsculas, números e hífen)."
  }
}

variable "region" {
  description = "Região GCP. Use us-central1, us-east1 ou us-west1 para manter os recursos dentro do Always Free Tier (Tier 1)."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east1", "us-west1"], var.region)
    error_message = "Para garantir elegibilidade ao Always Free Tier (Cloud Run Tier 1 + GCS 5 GB grátis), use us-central1, us-east1 ou us-west1."
  }
}

variable "environment" {
  description = "Ambiente de execução (dev, staging ou prod)."
  type        = string
  default     = "staging"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment deve ser dev, staging ou prod."
  }
}

variable "app_name" {
  description = "Nome base usado nos recursos criados no GCP."
  type        = string
  default     = "fishid-studio"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,24}$", var.app_name))
    error_message = "app_name deve conter apenas letras minúsculas, números e hífen (3 a 25 caracteres)."
  }
}

# --- Imagens Docker (deixe vazio no primeiro apply para bootstrap seguro) ---

variable "backend_image" {
  description = "URI completa da imagem Docker do backend no Artifact Registry. Se vazio, usa imagem placeholder do Cloud Run para bootstrap."
  type        = string
  default     = ""
}

variable "frontend_image" {
  description = "URI completa da imagem Docker do frontend no Artifact Registry. Se vazio, usa imagem placeholder do Cloud Run para bootstrap."
  type        = string
  default     = ""
}

# --- Limites de Recursos e Proteção de Custo (Free Tier) ---

variable "backend_cpu" {
  description = "vCPUs alocadas para o container do backend (apenas durante requisições)."
  type        = string
  default     = "1"
}

variable "backend_memory" {
  description = "Memória do container do backend (3Gi recomendado quando o modelo ~542 MB é baixado em /tmp; escala a 0 quando ocioso)."
  type        = string
  default     = "3Gi"
}

variable "frontend_cpu" {
  description = "vCPUs alocadas para o container do frontend (Streamlit)."
  type        = string
  default     = "1"
}

variable "frontend_memory" {
  description = "Memória do container do frontend (512Mi é suficiente para Streamlit)."
  type        = string
  default     = "512Mi"
}

variable "max_instances" {
  description = "Teto máximo de instâncias simultâneas (mínimo aceito pelo Cloud Run = 1). O desligamento quando ocioso é controlado por min_instance_count = 0."
  type        = number
  default     = 1

  validation {
    condition     = var.max_instances >= 1 && var.max_instances <= 10
    error_message = "O Cloud Run exige max_instances >= 1 (0 desligaria o serviço permanentemente). Para economizar quando ocioso, min_instance_count já está fixado em 0."
  }
}

variable "allow_public_access" {
  description = "Se true, libera acesso HTTPS público (allUsers) aos serviços Cloud Run para testes antes do domínio próprio."
  type        = bool
  default     = true
}

variable "custom_domain" {
  description = "Domínio próprio opcional para apontar ao Frontend no Cloud Run (ex: fishid.studio ou app.fishidstudio.me). Deixe vazio para usar apenas a URL *.run.app."
  type        = string
  default     = ""
}

# --- Configurações Não-Sensíveis da Aplicação ---

variable "storage_prefix" {
  description = "Prefixo de pasta dentro do bucket GCS para fotos coletadas."
  type        = string
  default     = "fishid_collected"
}

variable "model_path" {
  description = "Caminho local onde o modelo Keras fica em cache dentro do container Cloud Run."
  type        = string
  default     = "/tmp/modelo.keras"
}

variable "model_gcs_object" {
  description = "Caminho do objeto modelo.keras dentro do bucket GCS (mantém a imagem Docker leve dentro dos 0,5 GB grátis do Artifact Registry)."
  type        = string
  default     = "models/modelo.keras"
}

variable "normalize_div_255" {
  description = "Normalizar pixels por 255 no pré-processamento do modelo."
  type        = bool
  default     = true
}

variable "preserve_aspect_ratio" {
  description = "Preservar proporção da imagem com padding no pré-processamento."
  type        = bool
  default     = true
}

variable "github_url" {
  description = "URL do repositório/perfil GitHub exibido no frontend."
  type        = string
  default     = "https://github.com/viniciusscience/fishid-studio"
}

variable "contact_email" {
  description = "E-mail institucional exibido na interface do projeto."
  type        = string
  default     = "jose.8797080@edu.univali.br"
}

variable "coauthor_name" {
  description = "Nome do coautor/orientador exibido na interface."
  type        = string
  default     = "Prof. Dr. Rodrigo Sant'Ana"
}

# --- Guardrail Financeiro e Kill-Switch Automático (ex.: R$ 10 derruba tudo) ---

variable "enable_budget_alert" {
  description = "Se true, cria um alerta de orçamento no GCP Billing (requer billing_account_id)."
  type        = bool
  default     = false
}

variable "enable_budget_kill_switch" {
  description = "Se true, além do alerta cria uma Cloud Function (Free Tier) que desativa automaticamente o faturamento do projeto se o gasto atingir monthly_budget_amount."
  type        = bool
  default     = false
}

variable "kill_switch_dry_run" {
  description = "Se true, o kill-switch apenas registra log sem desvincular o faturamento (útil para testar antes)."
  type        = bool
  default     = false
}

variable "billing_account_id" {
  description = "ID da conta de faturamento GCP (ex: 012345-6789AB-CDEF01). Preencha apenas em terraform.tfvars local (nunca commitar)."
  type        = string
  default     = ""
  sensitive   = true
}

variable "budget_currency_code" {
  description = "Moeda da conta de faturamento GCP (ex: BRL ou USD)."
  type        = string
  default     = "BRL"
}

variable "monthly_budget_amount" {
  description = "Limite mensal de gasto antes de acionar o alerta/kill-switch (padrão: 10 = R$ 10)."
  type        = number
  default     = 10
}
