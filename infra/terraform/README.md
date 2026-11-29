# Infraestrutura como Código — FishID Studio (Terraform + GCP Always Free Tier)

Esta pasta contém toda a infraestrutura do **FishID Studio** descrita de forma declarativa, auditável e reproduzível com **Terraform**, projetada para rodar no **Google Cloud Always Free Tier** (com escala para zero e **kill-switch automático em R$ 10**) e permitir testes completos via HTTPS **antes de comprar um domínio próprio**.

---

## 1. Arquitetura provisionada

```mermaid
flowchart LR
    User["Usuário (HTTPS *.run.app)"] --> FE["Cloud Run: Frontend (Streamlit)<br/>min=0, max=1, 512Mi, Session Affinity"]
    FE -->|"HTTPS (BACKEND_URL)"| BE["Cloud Run: Backend (FastAPI + Keras)<br/>min=0, max=1, 3Gi, CPU on-demand"]
    BE -->|"ADC (sem chave JSON)"| GCS["Cloud Storage (GCS)<br/>us-central1 • 5 GB grátis<br/>• models/modelo.keras<br/>• fishid_collected/"]
    AR["Artifact Registry (Docker)<br/>Imagens leves + limpeza automática"] -.-> FE
    AR -.-> BE

    Budget["GCP Billing Budget<br/>Limite R$ 10 (50% / 80% / 100%)"] --> PubSub["Pub/Sub Topic<br/>10 GB/mês grátis"]
    PubSub --> KS["Cloud Function Gen2 (Kill-Switch)<br/>min=0, max=1, 256Mi<br/>Desativa faturamento se gasto >= R$ 10"]
```

### Por que `min_instance_count = 0` e `max_instances = 1`?
- **`min_instance_count = 0` (fixo no código):** quando ninguém está acessando o site, o Cloud Run **desliga tudo para 0 instâncias** e o custo ocioso é **R$ 0**.
- **`max_instances = 1` (padrão):** é o **menor teto permitido pelo Cloud Run** (`0` não é aceito porque impediria qualquer container de ligar quando você abrisse o site). Com `1`, nunca sobem containers paralelos extras.

### Por que o `modelo.keras` (~542 MB) vai para o GCS e não na imagem Docker?
- O `backend/.dockerignore` exclui `models/*.keras` do build Docker.
- O `scripts/deploy.ps1` envia o `modelo.keras` para o **bucket GCS** (onde o Always Free oferece **5 GB gratuitos/mês**), e o backend baixa o modelo automaticamente em `/tmp/modelo.keras` no cold start via `MODEL_GCS_URI`.
- O desenvolvimento local com `docker compose up` continua funcionando sem alterações porque monta `./backend/models:/app/models`.

---

## 2. Transparência sobre Custos, Free Tier e Kill-Switch de R$ 10

> [!IMPORTANT]
> **Google AI Pro vs Google Cloud (GCP):**
> A assinatura **Google AI Pro** (Gemini / Google One) é separada do **Google Cloud Platform (GCP)**. No GCP, você conta com o **Always Free Tier** (R$ 0 permanente dentro das cotas abaixo) e, em contas novas, **US$ 300 em créditos gratuitos por 90 dias**.

### Cotas do Google Cloud Always Free Tier utilizadas
A região é validada para **Tier 1** (`us-central1`, `us-east1` ou `us-west1`):

| Serviço | Cota Gratuita Mensal (Always Free) | Proteção configurada neste Terraform |
|---|---|---|
| **Cloud Run** | 2 milhões de requisições + 180.000 vCPU-s + 360.000 GiB-s | `min_instance_count = 0`, `cpu_idle = true`, `max_instances = 1` |
| **Cloud Storage (GCS)** | 5 GB Standard Storage (região única US) + 5k ops A / 50k ops B | Região única `US-CENTRAL1`, `versioning = false`, bucket privado |
| **Artifact Registry** | 0,5 GB grátis/mês | Modelo fora da imagem + limpeza automática de imagens antigas |
| **Pub/Sub + Cloud Functions Gen2** | 10 GB/mês (Pub/Sub) + 2 milhões de invocações/mês (Functions) | Usados pelo **Kill-Switch de R$ 10** (`min_instance_count = 0`) |

### Como funciona o Kill-Switch automático de R$ 10
Quando `enable_budget_kill_switch = true` e `billing_account_id` está preenchido no seu `terraform.tfvars` local:
1. O **GCP Billing Budget** monitora os gastos do projeto (alertas em 50%, 80% e 100% de **R$ 10**).
2. A cada atualização de custo, ele publica no **Pub/Sub**, que aciona a Cloud Function [kill_switch/main.py](kill_switch/main.py).
3. Se `costAmount >= budgetAmount` (R$ 10), a função chama a **Cloud Billing API** e **desvincula o faturamento do projeto automaticamente**, derrubando todos os serviços cobráveis.

> [!NOTE]
> **Transparência técnica sobre o Kill-Switch:** o relatório de faturamento do GCP pode levar alguns minutos (ou até algumas horas em cenários raros) para disparar o evento do Budget. Por isso combinamos **3 camadas de proteção**: `min_instance_count = 0` + `max_instances = 1` + **Kill-Switch em R$ 10** (e `terraform destroy` quando encerrar os testes).

---

## 3. Segurança e o que NUNCA vai para o Git

Os arquivos `.gitignore` (na raiz e em `infra/terraform/.gitignore`) bloqueiam automaticamente:
- `terraform.tfvars` e `*.tfvars.json` (onde ficam `project_id` e `billing_account_id`);
- `terraform.tfstate`, `*.tfstate.*` e `*.tfplan`;
- `.terraform/` e qualquer chave (`*credentials*.json`, `*service-account*.json`, `*.pem`, `*.key`).

Além disso, **nenhuma chave JSON é criada**: todas as identidades usam **Service Accounts nativas (ADC)** com princípio do menor privilégio.

---

## 4. Passo a passo para subir e testar

### Pré-requisitos
- **Terraform CLI** (`terraform version`) — instalado.
- **Google Cloud CLI** (`gcloud --version`) — instalado.
- **Docker Desktop** — aberto no momento do build/push.

### Passo 1 — Autenticar no Google Cloud (uma única vez)
```powershell
gcloud auth login
gcloud auth application-default login
gcloud config set project SEU-PROJECT-ID
```
Para descobrir seu `billing_account_id` (para ativar o Kill-Switch de R$ 10):
```powershell
gcloud billing accounts list
```

### Passo 2 — Criar seu `terraform.tfvars` local (nunca sobe para o Git)
```powershell
cd infra/terraform
Copy-Item terraform.tfvars.example terraform.tfvars
```
Preencha `project_id` e `billing_account_id` em `infra/terraform/terraform.tfvars`.

### Passo 3 — Bootstrap (cria bucket, registry, kill-switch e serviços iniciais)
```powershell
.\scripts\deploy.ps1 -Bootstrap
```

### Passo 4 — Subir o modelo para o GCS e publicar o FishID Studio real
```powershell
.\scripts\deploy.ps1 -Tag "v1.0.0"
```
Ao final, abra a `frontend_url` exibida no terminal (`https://fishid-studio-staging-frontend-....a.run.app`) para testar tudo antes de comprar um domínio!

### Passo 5 — Conectar seu domínio próprio grátis (opcional, R$ 0)
Quando resgatar seu domínio grátis no **GitHub Student Pack** (Name.com, Namecheap ou `.TECH`):
1. Verifique a propriedade do domínio uma única vez no [Google Search Console](https://search.google.com/search-console) com a mesma conta Google do `gcloud`.
2. Preencha `custom_domain = "seu-dominio.studio"` no seu `terraform.tfvars` local e rode `terraform apply`.
3. Rode `terraform output custom_domain_dns_records` e cole os registros (`A`/`AAAA` ou `CNAME`) no painel DNS do registrador. O Cloud Run emite o certificado HTTPS automaticamente (R$ 0).

### Passo 6 — Remover tudo quando terminar os testes
```powershell
terraform destroy
```
