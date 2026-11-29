# =============================================================================
# Variáveis da Infraestrutura — FishID Studio (Azure for Students / Free Grant)
# =============================================================================

variable "subscription_id" {
  description = "ID da sua assinatura Azure for Students (descubra com: az account show --query id -o tsv). Preencha apenas no terraform.tfvars local."
  type        = string
  sensitive   = true
}

variable "location" {
  description = "Região Azure (brazilsouth = São Paulo, liberada na política do Azure for Students)."
  type        = string
  default     = "brazilsouth"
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
  description = "Nome base dos recursos no Azure."
  type        = string
  default     = "fishid-studio"
}

# --- Imagens Docker (use GHCR ghcr.io = US$ 0/mês, evitando ACR pago de US$ 5/mês) ---

variable "backend_image" {
  description = "URI da imagem Docker do backend (ex.: ghcr.io/viniciusscience/fishid-studio-backend:v1.0.0). Vazio = imagem placeholder no bootstrap."
  type        = string
  default     = ""
}

variable "frontend_image" {
  description = "URI da imagem Docker do frontend (ex.: ghcr.io/viniciusscience/fishid-studio-frontend:v1.0.0). Vazio = imagem placeholder no bootstrap."
  type        = string
  default     = ""
}

# --- Limites de Recursos (Free Grant: 180k vCPU-s + 360k GiB-s + 2M req/mês grátis) ---

variable "backend_cpu" {
  description = "vCPUs do container do backend (apenas durante requisições)."
  type        = number
  default     = 1.0
}

variable "backend_memory" {
  description = "Memória do container do backend (2Gi para TensorFlow/Keras; escala a 0 quando ocioso)."
  type        = string
  default     = "2Gi"
}

variable "frontend_cpu" {
  description = "vCPUs do container do frontend (Streamlit)."
  type        = number
  default     = 0.5
}

variable "frontend_memory" {
  description = "Memória do container do frontend."
  type        = string
  default     = "1Gi"
}

variable "max_replicas" {
  description = "Teto máximo de réplicas simultâneas (min_replicas já é fixo em 0 = US$ 0 quando ocioso)."
  type        = number
  default     = 1

  validation {
    condition     = var.max_replicas >= 1 && var.max_replicas <= 5
    error_message = "max_replicas deve estar entre 1 e 5."
  }
}

# --- Domínio Próprio (fishid.tech com HTTPS grátis gerenciado pelo Azure) ---

variable "custom_domain" {
  description = "Domínio próprio opcional para o Frontend (ex.: fishid.tech ou app.fishid.tech). Ative somente após configurar os registros DNS na Namify."
  type        = string
  default     = ""
}

# --- Guardrail Financeiro + Kill-Switch Automático (~R$ 10 = US$ 2) ---

variable "alert_email" {
  description = "E-mail que receberá alertas de orçamento em 50%, 80% e 100% (e aviso se o Kill-Switch derrubar os containers)."
  type        = string
}

variable "monthly_budget_usd" {
  description = "Teto mensal em dólares (padrão: 2 USD ≈ R$ 10). Ao atingir 100%, dispara alerta por e-mail e derruba automaticamente os Container Apps."
  type        = number
  default     = 2
}

variable "enable_budget_kill_switch" {
  description = "Se true, provisiona o Budget + Action Group + Logic App (Consumption, grátis) que para os Container Apps automaticamente ao atingir monthly_budget_usd."
  type        = bool
  default     = true
}

# --- Configurações Não-Sensíveis da Aplicação ---

variable "model_blob_name" {
  description = "Nome do arquivo do modelo no Azure Blob Storage."
  type        = string
  default     = "modelo.keras"
}

variable "normalize_div_255" {
  description = "Normalizar pixels por 255 no pré-processamento do modelo."
  type        = bool
  default     = true
}

variable "preserve_aspect_ratio" {
  description = "Preservar proporção da imagem com padding."
  type        = bool
  default     = true
}

variable "github_url" {
  description = "URL do repositório GitHub exibida na interface."
  type        = string
  default     = "https://github.com/viniciusscience/fishid-studio"
}

variable "contact_email" {
  description = "E-mail institucional exibido na interface."
  type        = string
  default     = "jose.8797080@edu.univali.br"
}

variable "coauthor_name" {
  description = "Nome do coautor/orientador exibido na interface."
  type        = string
  default     = "Prof. Dr. Rodrigo Sant'Ana"
}
