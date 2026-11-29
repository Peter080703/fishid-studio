# =============================================================================
# Cloudflare Free Tier — DNS + WAF Anti-Bot na Borda (antes da Azure)
#
# Benefício FinOps:
#   Bots, crawlers e scanners são bloqueados diretamente na borda do Cloudflare
#   (R$ 0,00) ANTES de acordar o Container App na Azure (scale-to-zero preservado).
# =============================================================================

locals {
  asuid_record_name = var.subdomain == "@" ? "asuid" : "asuid.${var.subdomain}"
}

# 1. Registro CNAME apontando o domínio para o Azure Container App (proxy ativado)
resource "cloudflare_record" "frontend_cname" {
  zone_id = var.cloudflare_zone_id
  name    = var.subdomain
  type    = "CNAME"
  content = var.azure_frontend_fqdn
  ttl     = 1 # Automático quando proxied = true
  proxied = var.proxied
  comment = "FishID Studio Frontend (Azure Container Apps)"
}

# 2. Registro TXT asuid exigido pela Azure para validar posse do domínio próprio
resource "cloudflare_record" "azure_asuid" {
  zone_id = var.cloudflare_zone_id
  name    = local.asuid_record_name
  type    = "TXT"
  content = var.azure_domain_verification_id
  ttl     = 300
  proxied = false
  comment = "Azure Container Apps custom domain ownership verification"
}

# 3. Configurações de zona compatíveis com Streamlit (WebSockets + HTTPS estrito)
resource "cloudflare_zone_settings_override" "fishid" {
  zone_id = var.cloudflare_zone_id

  settings {
    ssl                      = "strict"
    always_use_https         = "on"
    automatic_https_rewrites = "on"
    min_tls_version          = "1.2"
    websockets               = "on"
    security_level           = "medium"
    browser_check            = "on"
  }
}

# 4. WAF Custom Rules (Plano Gratuito: até 5 regras) — bloqueia bots na borda
resource "cloudflare_ruleset" "edge_bot_protection" {
  zone_id     = var.cloudflare_zone_id
  name        = "FishID Studio — Edge Bot & Scanner Protection"
  description = "Bloqueia bots, crawlers e scanners na borda do Cloudflare antes de acordar a Azure."
  kind        = "zone"
  phase       = "http_request_firewall_custom"

  # Regra 1: Bloqueia varreduras de vulnerabilidades (/.env, /wp-*, *.php, /.git, etc.)
  rules {
    action      = "block"
    description = "Block vulnerability scanners and exploit paths at edge"
    enabled     = true
    expression  = "(http.request.uri.path contains \"/.env\") or (http.request.uri.path contains \"/.git\") or (http.request.uri.path contains \"/wp-\") or (http.request.uri.path contains \"/phpmyadmin\") or (http.request.uri.path contains \"/xmlrpc.php\") or (http.request.uri.path contains \"/cgi-bin\") or (http.request.uri.path contains \"/actuator\") or (ends_with(lower(http.request.uri.path), \".php\")) or (ends_with(lower(http.request.uri.path), \".asp\")) or (ends_with(lower(http.request.uri.path), \".aspx\")) or (ends_with(lower(http.request.uri.path), \".jsp\"))"
  }

  # Regra 2: Bloqueia crawlers de IA, SEO bots e clientes automatizados pelo User-Agent
  rules {
    action      = "block"
    description = "Block known bots, scrapers and empty User-Agent at edge"
    enabled     = true
    expression  = "(http.user_agent eq \"\") or (lower(http.user_agent) contains \"gptbot\") or (lower(http.user_agent) contains \"claudebot\") or (lower(http.user_agent) contains \"bytespider\") or (lower(http.user_agent) contains \"ahrefsbot\") or (lower(http.user_agent) contains \"semrushbot\") or (lower(http.user_agent) contains \"ccbot\") or (lower(http.user_agent) contains \"mj12bot\") or (lower(http.user_agent) contains \"dotbot\") or (lower(http.user_agent) contains \"petalbot\") or (lower(http.user_agent) contains \"yandexbot\") or (lower(http.user_agent) contains \"baiduspider\") or (lower(http.user_agent) contains \"scrapy\") or (lower(http.user_agent) contains \"zgrab\") or (lower(http.user_agent) contains \"censys\") or (lower(http.user_agent) contains \"shodan\") or (lower(http.user_agent) contains \"sqlmap\") or (lower(http.user_agent) contains \"nikto\") or (lower(http.user_agent) contains \"nuclei\") or (lower(http.user_agent) contains \"python-requests\") or (lower(http.user_agent) contains \"go-http-client\") or (lower(http.user_agent) contains \"curl/\") or (lower(http.user_agent) contains \"wget/\")"
  }

  # Regra 3: Managed Challenge para tráfego com pontuação de ameaça elevada
  rules {
    action      = "managed_challenge"
    description = "Challenge suspicious/high-threat traffic before hitting Azure"
    enabled     = true
    expression  = "(cf.threat_score gt 10) and not (http.request.uri.path eq \"/_stcore/health\")"
  }
}
