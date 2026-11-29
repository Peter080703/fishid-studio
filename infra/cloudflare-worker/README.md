# Cloudflare Worker — Proxy Anti-Bot Gratuito (FishID Studio)

Worker implantado no plano gratuito do Cloudflare (**100.000 requisições/dia grátis · R$ 0,00**) na frente do Azure Container App (`fishid-staging-web`).

- **URL pública protegida:** `https://fishid-studio.daftwarz.workers.dev`
- **O que faz na borda (sem acordar a Azure):**
  1. Serve `/robots.txt` (`Disallow: /`) direto do Cloudflare.
  2. Bloqueia (`403`) rotas de varredura (`/.env`, `/.git`, `/wp-*`, `*.php`, `/phpmyadmin`, etc.).
  3. Bloqueia (`403`) crawlers, bots de IA, scrapers e requisições com `User-Agent` vazio.
  4. Entre **22h00 e 07h59 BRT**, exibe uma página amigável de *Modo de economia noturna* sem encaminhar tráfego para a Azure.
  5. Para navegadores reais entre **08h00 e 21h59 BRT**, faz proxy transparente (HTTP + WebSocket `/_stcore/stream`) para o Azure Container App e injeta `X-Robots-Tag: noindex, nofollow, noarchive, nosnippet`.

## Variáveis configuradas no Worker
- `ORIGIN_HOST`: `fishid-staging-web.graysky-0eb97c75.brazilsouth.azurecontainerapps.io`
- `SLEEP_START_HOUR_BRT`: `22`
- `SLEEP_END_HOUR_BRT`: `8`
