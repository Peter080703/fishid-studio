variable "cloudflare_api_token" {
  description = "API Token do Cloudflare com permissões Zone:DNS:Edit, Zone:Zone Settings:Edit e Zone:Firewall Services:Edit."
  type        = string
  sensitive   = true
}

variable "cloudflare_zone_id" {
  description = "Zone ID do seu domínio no painel do Cloudflare (aba Overview -> coluna direita)."
  type        = string
}

variable "subdomain" {
  description = "Subdomínio a apontar para o FishID Studio (ex.: 'app' para app.fishid.tech, ou '@' para o domínio raiz)."
  type        = string
  default     = "app"
}

variable "azure_frontend_fqdn" {
  description = "FQDN do Container App Frontend na Azure (output `frontend_fqdn` do infra/terraform-azure)."
  type        = string
}

variable "azure_domain_verification_id" {
  description = "Valor TXT de validação `asuid` da Azure (output `custom_domain_verification_id` do infra/terraform-azure)."
  type        = string
}

variable "proxied" {
  description = "Se true (nuvem laranja), ativa o proxy/WAF/proteção anti-bot do Cloudflare na borda. Durante a validação inicial do certificado gerenciado da Azure, pode ser necessário deixar false por alguns minutos e depois ativar true."
  type        = bool
  default     = true
}
