# Infraestrutura como Código — FishID Studio (Terraform + Azure Container Apps)

Esta pasta contém a infraestrutura declarativa do **FishID Studio** no **Microsoft Azure**, projetada para **baixo custo operacional**, **isolamento de rede do backend**, **autenticação sem segredos estáticos (Managed Identity)** e **mitigação financeira automatizada**.

---

## 1. Arquitetura provisionada

```mermaid
flowchart LR
    User["Usuário (HTTPS)"] --> FE["Azure Container App: Frontend (Streamlit)<br/>Público • min=0, max=1 • 0.5 vCPU / 1Gi"]
    FE -->|"HTTPS Interno (external_enabled = false)"| BE["Azure Container App: Backend (FastAPI + Keras)<br/>PRIVADO • min=0, max=1 • 1.0 vCPU / 2Gi<br/>Probes: /health/live e /health/ready"]
    BE -->|"User-Assigned Managed Identity<br/>(Storage Blob Data Reader no container models)"| Blob["Azure Blob Storage Privado (LRS)<br/>models/modelo.keras (~542 MB)<br/>Zero SAS de 365 dias"]
    GHCR["GitHub Container Registry (ghcr.io)<br/>Imagens imutáveis por commit SHA"] -.-> FE
    GHCR -.-> BE
    LAW["Log Analytics Workspace (PerGB2018)<br/>Retenção 30 dias • Cota diária 0,1 GB/dia"] -.-> FE
    LAW -.-> BE

    Budget["Azure Budget (ex.: US$ 2/mês)<br/>50% real / 80% real / 100% previsto / 100% real"] --> AG["Action Group<br/>E-mail + Logic App"]
    AG --> Email["Alerta no E-mail"]
    AG --> LA["Logic App Kill-Switch (Consumption)<br/>Custom RBAC Role (apenas read + stop)<br/>POST .../containerApps/{name}/stop"]
```

### Decisões de segurança (P0)
- **Backend 100% privado (`external_enabled = false`):** todas as chamadas do Streamlit (`/info`, `/predict`, `/contribute`) são feitas no servidor Python, nunca pelo navegador. A API não fica exposta à internet pública.
- **Zero SAS persistente de 365 dias:** o backend usa **User-Assigned Managed Identity** (`id-fishid-<env>-api`) com a role `Storage Blob Data Reader` restrita exclusivamente ao container `models`. Não há chave de storage nem URL assinada no Terraform state ou em secrets do container.
- **Kill-Switch com RBAC de menor privilégio:** o Logic App recebe uma **Custom Role** (`FishID Container Apps Stopper`) contendo apenas `Microsoft.App/containerApps/read` e `Microsoft.App/containerApps/stop/action` no Resource Group (em vez de `Contributor`). As duas ações (`stop_backend` e `stop_frontend`) executam de forma **independente** (`runAfter = {}`, 3 retries de 10s), usando o endpoint oficial `POST .../stop?api-version=2024-03-01` — que impede novas requisições de reativarem os containers (diferente de `scale-to-zero`).
- **Validação de uploads na API:** o backend valida tamanho máximo (`FISHID_MAX_UPLOAD_MB = 10` MB → HTTP `413`) e formato de imagem (`JPEG`, `PNG`, `WEBP`, `BMP`, `TIFF` → HTTP `415`).
- **Certificado HTTPS Gerenciado:** `domain.tf` usa `azurerm_container_app_environment_managed_certificate` (suportado nativamente no provider `azurerm >= 4.69.0`, fixado em `4.81.0` no `.terraform.lock.hcl`) com `SniEnabled` e `ignore_changes` para evitar drift.

---

## 2. Transparência FinOps — Custos, Franquias e Limitações

> [!IMPORTANT]
> **Esta documentação NÃO promete custo zero absoluto nem teto financeiro rígido.**
> Valores, elegibilidade de franquias e moedas variam por região e tipo de assinatura (consulte [Preços do Azure Container Apps](https://azure.microsoft.com/pricing/details/container-apps/) e o Cost Analysis da sua assinatura).

### Recursos provisionados e comportamento de custo
| Recurso | Franquia / Modelo de Cobrança | Observações e Limitações |
|---|---|---|
| **Azure Container Apps (Consumption)** | Franquia mensal compartilhada por assinatura: **180.000 vCPU-s**, **360.000 GiB-s** e **2.000.000 requisições/mês**. | Com backend (1,0 vCPU / 2 GiB) e frontend (0,5 vCPU / 1 GiB) ativos simultaneamente (**1,5 vCPU / 3 GiB**), a franquia se esgota em ~**33h20min/mês** de uso contínuo. Sessões WebSocket abertas no Streamlit mantêm o frontend ativo enquanto conectadas. |
| **Log Analytics Workspace (`PerGB2018`)** | Retenção padrão de 30 dias; cota diária configurada em `0,1 GB/dia` (~3 GB/mês). | A cota diária limita ingestão excessiva, mas **não é garantia absoluta de custo zero** caso a franquia de ingestão da assinatura já esteja consumida por outros recursos. |
| **Azure Blob Storage (Standard LRS)** | Armazenamento (~542 MB para `modelo.keras`) + operações de leitura/escrita + eventual transferência. | `STORAGE_BACKEND=local` no container é **efêmero** (fotos salvas localmente somem ao reiniciar a réplica). Para persistir contribuições de usuários no Azure, configure um container separado no Blob Storage. |
| **GitHub Container Registry (`ghcr.io`)** | Gratuito para pacotes públicos. | Substitui o Azure Container Registry Basic (que teria custo fixo mensal). |
| **Budget + Action Group + Logic App (Consumption)** | Cobrança por execução/ação no Logic App Consumption; sem custo de reserva ocioso. | O **Budget mensal (padrão: 2 na moeda da assinatura)** sofre atraso natural de contabilização do Azure Cost Management e **não interrompe** cobranças de Storage ou Logs — ele atua como camada de alerta antecipado (50%, 80%, 100% previsto) e mitigação automática dos Container Apps em 100%. |

---

## 3. Procedimentos Operacionais

### 3.1. Pré-requisitos e Autenticação
- **Terraform** (`>= 1.6.0`, lockfile validado com `azurerm 4.81.0`, `random 3.9.1`, `time 0.14.2`).
- **Azure CLI (`az`)** autenticado com MFA (`az login`).
- Para criar a Custom Role RBAC (`use_custom_kill_switch_role = true`), o operador precisa de permissão **Owner** ou **User Access Administrator** no escopo da assinatura/Resource Group.
- Para upload do modelo sem Shared Key (`--auth-mode login`), o operador precisa da role **Storage Blob Data Contributor** na Storage Account ou container `models`.

### 3.2. Bootstrap e Deploy
```powershell
cd infra/terraform-azure
Copy-Item terraform.tfvars.example terraform.tfvars
# Edite terraform.tfvars com subscription_id e alert_email (nunca commitar!)

# 1. Revisar plano sem alterar nada na nuvem
.\scripts\deploy.ps1 -Bootstrap -PlanOnly

# 2. Bootstrap inicial (com sua aprovação)
.\scripts\deploy.ps1 -Bootstrap

# 3. Deploy com tag imutável por commit SHA (envia modelo via Entra ID + build/push + apply)
.\scripts\deploy.ps1 -GithubUser "viniciusscience" -Tag "sha-$(git rev-parse --short=12 HEAD)"
```
*(O script grava as referências de imagens em `images.auto.tfvars` para que `terraform apply` posteriores — como ajustes de domínio — não revertam os containers para a imagem placeholder.)*

### 3.3. Domínio Customizado (`app.fishid.tech` vs `fishid.tech`)
1. Faça o primeiro deploy com `custom_domain = ""`.
2. Obtenha `frontend_fqdn` e `custom_domain_verification_id` com `terraform output`.
3. Configure os registros DNS no registrador **antes** de preencher `custom_domain`:
   - **Subdomínio (`app.fishid.tech`):** `CNAME app -> <frontend_fqdn>` + `TXT asuid.app -> <custom_domain_verification_id>`.
   - **Domínio raiz (`fishid.tech`):** `A @ -> <static_ip_address>` + `TXT asuid -> <custom_domain_verification_id>`.
   - *Nota:* ambientes **Express** do Azure Container Apps (comuns em assinaturas estudantis) retornam `ExpressCustomDomainsNotSupported`; nesse cenário, use redirecionamento DNS no registrador ou verifique disponibilidade de ambiente Standard.
4. Preencha `custom_domain` no `terraform.tfvars` e execute `terraform plan` / `terraform apply`.

### 3.4. Teste Controlado e Recuperação do Kill-Switch
**Como testar de forma controlada (sem esperar gastar US$ 2):**
1. No Portal do Azure, abra o Logic App `logic-fishid-studio-<env>-killswitch` → **Run Trigger** (execução manual do trigger HTTP).
2. Verifique no **Run History** que `stop-backend-container-app` e `stop-frontend-container-app` retornaram `200 OK` ou `202 Accepted`.
3. Tente acessar a `frontend_url`: novas requisições **não devem reativar** o container parado.

**Como reativar manualmente após parada pelo Kill-Switch:**
```powershell
# Reativar via Azure ARM REST API após revisar custos no Cost Analysis
$sub = az account show --query id -o tsv
$rg  = "rg-fishid-studio-staging"
az rest --method POST --url "https://management.azure.com/subscriptions/$sub/resourceGroups/$rg/providers/Microsoft.App/containerApps/fishid-staging-api/start?api-version=2024-03-01"
az rest --method POST --url "https://management.azure.com/subscriptions/$sub/resourceGroups/$rg/providers/Microsoft.App/containerApps/fishid-staging-web/start?api-version=2024-03-01"
```
> [!WARNING]
> **Cuidado com reativação acidental:** um novo `terraform apply` que crie uma nova revisão do Container App pode reativar o serviço. Antes de rodar novos deploys após um acionamento do Kill-Switch, revise a causa do gasto no Cost Analysis.

### 3.5. Rollback de Imagens
Como as imagens usam tags imutáveis (`sha-<commit>`), para fazer rollback basta alterar `backend_image` / `frontend_image` em `images.auto.tfvars` para a tag anterior e rodar `terraform apply`.

### 3.6. Migração para State Remoto (Proposta — não executada automaticamente)
Para evitar perda do `terraform.tfstate` local, recomenda-se criar um Resource Group separado (`rg-fishid-tfstate`) com uma Storage Account dedicada, container privado `tfstate`, autenticação Entra ID (`use_azuread_auth = true`) e lease locking nativo:
1. Crie o storage de state em um Resource Group **fora** de `rg-fishid-studio-staging`.
2. Faça backup criptografado/local do `terraform.tfstate` atual (nunca no Git).
3. Descomente o bloco `backend "azurerm"` em `versions.tf` e rode `terraform init -migrate-state`.

### 3.7. Destruição Segura
`prevent_deletion_if_contains_resources = true` impede que o Terraform apague o Resource Group caso existam recursos criados manualmente fora do state. Para encerrar toda a stack gerenciada:
```powershell
terraform plan -destroy
terraform destroy
```

### 3.8. Proposta de CI/CD com OIDC (sem secrets permanentes)
- O workflow `.github/workflows/terraform-validate.yml` já valida PRs com `terraform fmt -check`, `terraform init -backend=false` e `terraform validate` **sem nenhuma credencial cloud** (seguro para forks).
- Para deploy automatizado futuro (somente após aprovação): configurar **Federated Identity Credentials (OIDC)** entre GitHub Actions e uma App Registration no Entra ID, em um GitHub Environment protegido com **aprovação manual obrigatória** e sem nunca publicar arquivos `.tfplan` como artefatos públicos.
