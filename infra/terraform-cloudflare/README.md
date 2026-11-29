# Cloudflare Free Tier — Proteção Anti-Bot na Borda (FishID Studio)

Este módulo Terraform configura **gratuitamente** o Cloudflare na frente do `fishid-staging-web` (Azure Container Apps), bloqueando bots, crawlers e scanners **antes** de acordar o container na Azure.

## Passo a passo quando tiver seu domínio próprio

1. **Crie uma conta gratuita no Cloudflare** e adicione seu domínio (ex.: `fishid.tech`).
2. **Gere um API Token** em *My Profile → API Tokens → Create Token* com permissões:
   - `Zone → DNS → Edit`
   - `Zone → Zone Settings → Edit`
   - `Zone → Firewall Services → Edit`
3. **Crie o `terraform.tfvars` local** a partir do exemplo:
   ```powershell
   cd infra\terraform-cloudflare
   Copy-Item terraform.tfvars.example terraform.tfvars
   ```
   Preencha `cloudflare_api_token`, `cloudflare_zone_id` e `subdomain`.
4. **Validação inicial do certificado gerenciado na Azure**:
   - No primeiro `terraform apply` do Cloudflare, deixe `proxied = false` para a Azure emitir o certificado HTTPS gerenciado.
   - Em `infra/terraform-azure/terraform.tfvars`, preencha `custom_domain = "app.seudominio.com"` e rode `terraform apply`.
5. **Ative a proteção na borda + trave a origem na Azure**:
   - Em `infra/terraform-cloudflare/terraform.tfvars`, mude para `proxied = true` e rode `terraform apply`.
   - Em `infra/terraform-azure/terraform.tfvars`, adicione `enable_cloudflare_origin_lockdown = true` e rode `terraform apply`.
   - A partir daí, **nenhum bot consegue contornar o Cloudflare** acessando `*.azurecontainerapps.io` diretamente.
