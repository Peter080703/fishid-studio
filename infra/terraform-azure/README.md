# Infraestrutura como Código — FishID Studio (Terraform + Azure for Students Free Tier)

Esta stack provisiona o **FishID Studio** no **Microsoft Azure for Students** usando apenas recursos da **camada gratuita (Free Grant)**, com **escala para zero**, **imagens Docker grátis no GHCR (sem ACR pago)**, suporte ao domínio **`fishid.tech`** e **alerta por e-mail + Kill-Switch automático em US$ 2 (~R$ 10)**.

---

## 1. Arquitetura provisionada (US$ 0 ocioso)

```mermaid
flowchart LR
    User["Usuário (https://fishid.tech ou *.azurecontainerapps.io)"] --> FE["Azure Container App: Frontend (Streamlit)<br/>min=0, max=1, 0.5 vCPU, 1Gi"]
    FE -->|"HTTPS (BACKEND_URL)"| BE["Azure Container App: Backend (FastAPI + Keras)<br/>min=0, max=1, 1.0 vCPU, 2Gi"]
    BE -->|"SAS somente-leitura (Secret)"| Blob["Azure Blob Storage privado<br/>models/modelo.keras (~542 MB)<br/>5 GB grátis (Azure for Students)"]
    GHCR["GitHub Container Registry (ghcr.io)<br/>US$ 0/mês (evita ACR pago de US$ 5/mês)"] -.-> FE
    GHCR -.-> BE

    Budget["Azure Budget (US$ 2 ≈ R$ 10)<br/>Alertas 50% / 80% / 100%"] --> AG["Action Group<br/>E-mail + Webhook"]
    AG --> Email["Alerta no seu E-mail"]
    AG --> LA["Logic App Kill-Switch (Consumption, grátis)<br/>Managed Identity -> PARA Backend e Frontend"]
```

---

## 2. Transparência total de custos e proteções

| Recurso | Camada Gratuita | Proteção configurada |
|---|---|---|
| **Azure Container Apps** | 180.000 vCPU-s + 360.000 GiB-s + 2M req/mês grátis | `min_replicas = 0`, `max_replicas = 1`, `logs_destination = "none"` (sem Log Analytics pago) |
| **GitHub Container Registry (`ghcr.io`)** | 100% grátis para imagens públicas | Substitui o Azure Container Registry Basic (que custaria ~US$ 5/mês) |
| **Azure Blob Storage (LRS)** | 5 GB grátis por 12 meses no Azure for Students | Container `models` privado + SAS somente-leitura |
| **Budget + Action Group + Logic App** | Grátis (4.000 ações/mês no Logic App Consumption) | E-mail em 50%, 80% e 100% de **US$ 2 (~R$ 10)** + **parada automática dos 2 containers em 100%** |
| **Azure for Students (nativo)** | US$ 100 de crédito sem cartão | Pausa automaticamente se os créditos acabarem (nunca cobra no cartão) |

---

## 3. Passo a passo para subir

### Passo 1 — Autenticar no Azure CLI e pegar seu `subscription_id`
```powershell
az login
az account show --query id -o tsv
```

### Passo 2 — Criar seu `terraform.tfvars` local (nunca vai para o Git)
```powershell
cd infra/terraform-azure
Copy-Item terraform.tfvars.example terraform.tfvars
```
Preencha `subscription_id` e `alert_email` em `infra/terraform-azure/terraform.tfvars`.

### Passo 3 — Bootstrap (cria Storage, Container Apps e Kill-Switch de US$ 2)
```powershell
.\scripts\deploy.ps1 -Bootstrap
```

### Passo 4 — Autenticar Docker no GHCR (grátis) e publicar o FishID Studio
Crie um Personal Access Token no GitHub com escopo `write:packages` e faça login uma vez:
```powershell
echo SEU_TOKEN_GITHUB | docker login ghcr.io -u viniciusscience --password-stdin
.\scripts\deploy.ps1 -GithubUser "viniciusscience" -Tag "v1.0.0"
```
*(No GitHub → Packages, deixe os dois pacotes `fishid-studio-backend` e `fishid-studio-frontend` como **Public** para o Azure puxar sem precisar de credenciais.)*

### Passo 5 — Conectar seu domínio `fishid.tech` (na aba DNS da Namify)
1. Rode `terraform output` e copie `frontend_fqdn` e `custom_domain_verification_id`.
2. Na aba **DNS** da Namify (`namify.get.tech/dashboard/manage-domain`), crie:
   - `CNAME` → Nome: `app` (ou `@` se suportar ALIAS) → Valor: `<frontend_fqdn>`
   - `TXT` → Nome: `asuid.app` (ou `asuid`) → Valor: `<custom_domain_verification_id>`
3. Preencha `custom_domain = "app.fishid.tech"` no `terraform.tfvars` local e rode `terraform apply`.

### Passo 6 — Remover tudo quando quiser
```powershell
terraform destroy
```
