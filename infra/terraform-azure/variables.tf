# =============================================================================
# Variáveis da Infraestrutura — FishID Studio (Azure Container Apps Consumption)
# =============================================================================

variable "subscription_id" {
  description = "ID da sua assinatura Azure (descubra com: az account show --query id -o tsv). Preencha apenas em terraform.tfvars local."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.subscription_id))
    error_message = "subscription_id deve ser um UUID válido do Azure."
  }
}

variable "location" {
  description = "Região Azure (ex.: brazilsouth). Verifique as regiões permitidas na política da sua assinatura."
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
  description = "Nome base dos recursos no Azure (3 a 18 caracteres: letras minúsculas, números e hífen)."
  type        = string
  default     = "fishid-studio"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,17}$", var.app_name))
    error_message = "app_name deve conter apenas letras minúsculas, números e hífen (3 a 18 caracteres)."
  }
}

# --- Imagens Docker (prefira tags imutáveis por commit SHA ou digest no GHCR) ---

variable "backend_image" {
  description = "URI da imagem Docker do backend (ex.: ghcr.io/viniciusscience/fishid-studio-backend:<sha>). Vazio = placeholder apenas no bootstrap."
  type        = string
  default     = ""
}

variable "frontend_image" {
  description = "URI da imagem Docker do frontend (ex.: ghcr.io/viniciusscience/fishid-studio-frontend:<sha>). Vazio = placeholder apenas no bootstrap."
  type        = string
  default     = ""
}

# --- Recursos dos Containers (Consumption: proporção fixa 2 GiB por 1 vCPU) ---

variable "backend_cpu" {
  description = "vCPUs do container do backend (Consumption suporta múltiplos de 0.25 até 4.0)."
  type        = number
  default     = 1.0

  validation {
    condition     = contains([0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.25, 2.5, 2.75, 3.0, 3.25, 3.5, 3.75, 4.0], var.backend_cpu)
    error_message = "backend_cpu deve ser um valor suportado pelo Azure Container Apps Consumption (0.25 a 4.0 em passos de 0.25)."
  }
}

variable "backend_memory" {
  description = "Memória do backend no formato '<N>Gi' (deve obedecer à proporção 2 GiB por 1 vCPU do Consumption)."
  type        = string
  default     = "2Gi"

  validation {
    condition     = contains(["0.5Gi", "1Gi", "1.5Gi", "2Gi", "2.5Gi", "3Gi", "3.5Gi", "4Gi", "4.5Gi", "5Gi", "5.5Gi", "6Gi", "6.5Gi", "7Gi", "7.5Gi", "8Gi"], var.backend_memory)
    error_message = "backend_memory deve ser um valor suportado pelo Azure Container Apps Consumption (0.5Gi a 8Gi)."
  }
}

variable "frontend_cpu" {
  description = "vCPUs do container do frontend (Streamlit)."
  type        = number
  default     = 0.5

  validation {
    condition     = contains([0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0], var.frontend_cpu)
    error_message = "frontend_cpu deve estar entre 0.25 e 2.0 em passos de 0.25."
  }
}

variable "frontend_memory" {
  description = "Memória do frontend no formato '<N>Gi' (proporção 2 GiB por 1 vCPU)."
  type        = string
  default     = "1Gi"

  validation {
    condition     = contains(["0.5Gi", "1Gi", "1.5Gi", "2Gi", "2.5Gi", "3Gi", "3.5Gi", "4Gi"], var.frontend_memory)
    error_message = "frontend_memory deve estar entre 0.5Gi e 4Gi."
  }
}

variable "max_replicas" {
  description = "Teto máximo de réplicas simultâneas (inteiro entre 1 e 5; min_replicas é fixo em 0)."
  type        = number
  default     = 1

  validation {
    condition     = floor(var.max_replicas) == var.max_replicas && var.max_replicas >= 1 && var.max_replicas <= 5
    error_message = "max_replicas deve ser um número inteiro entre 1 e 5."
  }
}

# --- Domínio Próprio e Certificado HTTPS Gerenciado ---

variable "custom_domain" {
  description = "Domínio próprio opcional para o Frontend (ex.: app.fishid.tech ou fishid.tech). Deixe vazio no bootstrap inicial."
  type        = string
  default     = ""

  validation {
    condition     = var.custom_domain == "" || can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,}$", var.custom_domain))
    error_message = "custom_domain deve ser vazio ou um hostname DNS válido em minúsculas (ex.: app.fishid.tech)."
  }
}

variable "enable_managed_certificate" {
  description = "Se true e custom_domain estiver preenchido, provisiona certificado HTTPS gerenciado pelo Azure com vínculo SNI."
  type        = bool
  default     = true
}

variable "domain_control_validation" {
  description = "Método de validação do certificado gerenciado ('HTTP' funciona para raiz e subdomínios; 'CNAME' para subdomínios)."
  type        = string
  default     = "HTTP"

  validation {
    condition     = contains(["HTTP", "CNAME"], var.domain_control_validation)
    error_message = "domain_control_validation deve ser HTTP ou CNAME."
  }
}

variable "enable_cloudflare_origin_lockdown" {
  description = "Se true, restringe o ingress do Frontend APENAS às faixas IPv4 oficiais do Cloudflare (impede bots de contornar o Cloudflare via *.azurecontainerapps.io). Ative somente após apontar o domínio no Cloudflare."
  type        = bool
  default     = false
}

variable "cloudflare_ipv4_cidrs" {
  description = "Faixas IPv4 oficiais de saída do Cloudflare (https://www.cloudflare.com/ips-v4/)."
  type        = list(string)
  default = [
    "173.245.48.0/20",
    "103.21.244.0/22",
    "103.22.200.0/22",
    "103.31.4.0/22",
    "141.101.64.0/18",
    "108.162.192.0/18",
    "190.93.240.0/20",
    "188.114.96.0/20",
    "197.234.240.0/22",
    "198.41.128.0/17",
    "162.158.0.0/15",
    "104.16.0.0/13",
    "104.24.0.0/14",
    "172.64.0.0/13",
    "131.0.72.0/22",
  ]
}

# --- Guardrail Financeiro + Kill-Switch Automático ---

variable "alert_email" {
  description = "E-mail que receberá alertas de orçamento (50%, 80%, 100% real e 100% previsto)."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email deve ser um endereço de e-mail válido."
  }
}

variable "monthly_budget_usd" {
  description = "Orçamento operacional mensal na moeda da assinatura (padrão: 2). Não é um teto rígido absoluto; serve como gatilho de alerta e parada dos Container Apps."
  type        = number
  default     = 2

  validation {
    condition     = var.monthly_budget_usd > 0
    error_message = "monthly_budget_usd deve ser maior que zero."
  }
}

variable "budget_start_date" {
  description = "Data inicial do orçamento no formato YYYY-MM-01T00:00:00Z. Se vazio, usa o primeiro dia do mês de criação do state."
  type        = string
  default     = ""

  validation {
    condition     = var.budget_start_date == "" || can(regex("^[0-9]{4}-[0-9]{2}-01T00:00:00Z$", var.budget_start_date))
    error_message = "budget_start_date deve ser vazio ou estar no formato YYYY-MM-01T00:00:00Z (primeiro dia do mês)."
  }
}

variable "enable_budget_kill_switch" {
  description = "Se true, provisiona Budget + Action Group + Logic App (Consumption) para parar os Container Apps quando o orçamento atingir 100%."
  type        = bool
  default     = true
}

variable "use_custom_kill_switch_role" {
  description = "Se true, cria role RBAC customizada de menor privilégio (apenas read + stop em Microsoft.App/containerApps). Requer permissão Owner/User Access Administrator."
  type        = bool
  default     = true
}

variable "enable_nightly_shutdown" {
  description = "Se true, cria Logic App agendada (gratuita) para parar os Container Apps todos os dias no horário configurado (horário de Brasília)."
  type        = bool
  default     = true
}

variable "nightly_shutdown_hour_brt" {
  description = "Hora do desligamento automático diário no fuso de Brasília (0 a 23; padrão: 22 = 22h00 BRT)."
  type        = number
  default     = 22

  validation {
    condition     = floor(var.nightly_shutdown_hour_brt) == var.nightly_shutdown_hour_brt && var.nightly_shutdown_hour_brt >= 0 && var.nightly_shutdown_hour_brt <= 23
    error_message = "nightly_shutdown_hour_brt deve ser um número inteiro entre 0 e 23."
  }
}

variable "enable_morning_startup" {
  description = "Se true, cria Logic App agendada (gratuita) para religar os Container Apps pela manhã no horário configurado (horário de Brasília). Com min_replicas=0, permanece em 0 réplicas até receber acesso."
  type        = bool
  default     = true
}

variable "morning_startup_hour_brt" {
  description = "Hora do religamento automático diário no fuso de Brasília (0 a 23; padrão: 8 = 08h00 BRT)."
  type        = number
  default     = 8

  validation {
    condition     = floor(var.morning_startup_hour_brt) == var.morning_startup_hour_brt && var.morning_startup_hour_brt >= 0 && var.morning_startup_hour_brt <= 23
    error_message = "morning_startup_hour_brt deve ser um número inteiro entre 0 e 23."
  }
}

variable "frontend_idle_timeout_minutes" {
  description = "Minutos sem interação do usuário antes de encerrar automaticamente o WebSocket da aba do Streamlit (permite scale-to-zero em 5 min; 0 desativa)."
  type        = number
  default     = 5

  validation {
    condition     = floor(var.frontend_idle_timeout_minutes) == var.frontend_idle_timeout_minutes && var.frontend_idle_timeout_minutes >= 0 && var.frontend_idle_timeout_minutes <= 120
    error_message = "frontend_idle_timeout_minutes deve ser um número inteiro entre 0 e 120."
  }
}

# --- Armazenamento do Modelo e Segurança da Aplicação ---

variable "model_blob_name" {
  description = "Nome do blob do modelo Keras no container privado 'models'."
  type        = string
  default     = "modelo.keras"
}

variable "model_sha256" {
  description = "Checksum SHA-256 opcional do modelo Keras para validação de integridade após download."
  type        = string
  default     = ""

  validation {
    condition     = var.model_sha256 == "" || can(regex("^[0-9a-fA-F]{64}$", var.model_sha256))
    error_message = "model_sha256 deve ser vazio ou um hash SHA-256 hexadecimal de 64 caracteres."
  }
}

variable "disable_storage_shared_key" {
  description = "Se true, desabilita acesso por Shared Key na Storage Account (ative após validar upload via Entra ID --auth-mode login)."
  type        = bool
  default     = false
}

variable "max_upload_mb" {
  description = "Tamanho máximo de imagem aceito pela API FastAPI em MB."
  type        = number
  default     = 10

  validation {
    condition     = var.max_upload_mb >= 1 && var.max_upload_mb <= 50
    error_message = "max_upload_mb deve estar entre 1 e 50 MB."
  }
}

variable "log_analytics_daily_quota_gb" {
  description = "Cota diária máxima de ingestão no Log Analytics Workspace em GB (padrão: 0.1 GB/dia ≈ 3 GB/mês)."
  type        = number
  default     = 0.1

  validation {
    condition     = var.log_analytics_daily_quota_gb > 0 && var.log_analytics_daily_quota_gb <= 1
    error_message = "log_analytics_daily_quota_gb deve estar entre 0 e 1 GB/dia."
  }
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

# --- Variáveis Opcionais do Frontend (preencha apenas no terraform.tfvars local) ---

variable "pix_key" {
  description = "Chave PIX opcional para apoio à pesquisa (armazenada como Secret no Container App; nunca commitar)."
  type        = string
  default     = ""
  sensitive   = true
}

variable "pix_payload" {
  description = "Payload PIX Copia-e-Cola opcional (armazenado como Secret no Container App; nunca commitar)."
  type        = string
  default     = ""
  sensitive   = true
}

variable "support_url" {
  description = "URL opcional de apoio ao projeto."
  type        = string
  default     = ""
}

variable "gdrive_folder_url" {
  description = "URL opcional da pasta pública/compartilhada no Google Drive com fotos da galeria."
  type        = string
  default     = ""
  sensitive   = true
}

variable "em_experiments_blob_name" {
  description = "Nome do arquivo ZIP com os experimentos de monitoramento no convés (EM) no container privado 'models'."
  type        = string
  default     = "experimentos_em.zip"
}
