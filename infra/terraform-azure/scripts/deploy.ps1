<#
.SYNOPSIS
    Script seguro e verificável de upload do modelo (Entra ID), build/push (GHCR) e deploy Terraform no Azure.

.DESCRIPTION
    - Verifica $LASTEXITCODE imediatamente após cada comando externo (az, docker, terraform).
    - Usa `terraform init` sem `-upgrade` (respeita .terraform.lock.hcl).
    - Em `-PlanOnly`, não faz upload, build, push nem apply (apenas init + plan).
    - Persiste as referências de imagens em `images.auto.tfvars` (não sensível) para evitar
      regressão ao placeholder em applies posteriores (ex.: alteração de domínio).
    - Usa autenticação Entra ID (`--auth-mode login`) no Azure Blob Storage.
#>

[CmdletBinding()]
param(
    [string]$GithubUser = "viniciusscience",
    [string]$Tag = "",
    [string]$ModelBlobName = "modelo.keras",
    [switch]$Bootstrap,
    [switch]$PlanOnly,
    [switch]$SkipModelUpload
)

$ErrorActionPreference = "Stop"

function Invoke-Checked {
    param(
        [Parameter(Mandatory = $true)][string]$StepName,
        [Parameter(Mandatory = $true)][scriptblock]$Command
    )
    & $Command
    if ($LASTEXITCODE -ne 0) {
        throw "Falha na etapa '$StepName' (exit code: $LASTEXITCODE). Execução interrompida."
    }
}

$tfDir   = Resolve-Path (Join-Path $PSScriptRoot "..")
$repoDir = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")

if (-not (Test-Path (Join-Path $tfDir "terraform.tfvars"))) {
    throw "Arquivo 'infra/terraform-azure/terraform.tfvars' não encontrado. Copie 'terraform.tfvars.example' para 'terraform.tfvars' e preencha subscription_id e alert_email."
}

# Valida autenticação Azure antes de qualquer operação
Write-Host "[Pré-check] Validando sessão Azure CLI..." -ForegroundColor Cyan
$activeSub = (& az account show --query id -o tsv 2>$null)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($activeSub)) {
    throw "Sessão Azure CLI não autenticada. Execute 'az login' antes de rodar este script."
}

# Se Tag não for informada, deriva tag imutável a partir do commit Git atual
if ([string]::IsNullOrWhiteSpace($Tag)) {
    $gitSha = (& git -C $repoDir rev-parse --short=12 HEAD 2>$null)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($gitSha)) {
        throw "Não foi possível obter o commit SHA do Git. Informe -Tag explicitamente (ex.: -Tag 'sha-abc1234')."
    }
    $Tag = "sha-$gitSha"
}

Push-Location $tfDir
try {
    # Respeita .terraform.lock.hcl (sem -upgrade)
    Invoke-Checked "terraform init" { terraform init -input=false }

    if ($Bootstrap) {
        Write-Host "`n[Bootstrap] Provisionamento inicial da infraestrutura no Azure..." -ForegroundColor Cyan
        if ($PlanOnly) {
            Invoke-Checked "terraform plan (bootstrap)" { terraform plan -input=false }
        } else {
            Invoke-Checked "terraform apply (bootstrap)" { terraform apply -input=false }
        }
        return
    }

    $storageAccount = (& terraform output -raw storage_account_name 2>$null)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($storageAccount)) {
        throw "Output 'storage_account_name' indisponível. Execute primeiro: .\scripts\deploy.ps1 -Bootstrap"
    }

    $modelsContainer = (& terraform output -raw models_container_name 2>$null)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($modelsContainer)) {
        throw "Output 'models_container_name' indisponível."
    }

    $ghUser      = $GithubUser.ToLower()
    $backendImg  = "ghcr.io/$ghUser/fishid-studio-backend:$Tag"
    $frontendImg = "ghcr.io/$ghUser/fishid-studio-frontend:$Tag"

    if ($PlanOnly) {
        Write-Host "`n[PlanOnly] Modo somente leitura (sem upload, build, push ou apply)." -ForegroundColor Yellow
        Write-Host "  Nota: 'terraform plan' consulta a API do Azure para comparar o estado." -ForegroundColor DarkGray
        Write-Host "  Backend : $backendImg"
        Write-Host "  Frontend: $frontendImg"
        Write-Host "  Blob    : $storageAccount/$modelsContainer/$ModelBlobName`n"
        Invoke-Checked "terraform plan" {
            terraform plan -input=false `
                -var="backend_image=$backendImg" `
                -var="frontend_image=$frontendImg" `
                -var="model_blob_name=$ModelBlobName"
        }
        return
    }

    $localModel = Join-Path $repoDir "backend\models\$ModelBlobName"
    if ($SkipModelUpload) {
        Write-Host "`n[1/4] Verificando existência do blob '$ModelBlobName' via Entra ID..." -ForegroundColor Cyan
        $exists = (& az storage blob exists `
            --account-name $storageAccount `
            --container-name $modelsContainer `
            --name $ModelBlobName `
            --auth-mode login `
            --query exists -o tsv)
        if ($LASTEXITCODE -ne 0 -or $exists -ne "true") {
            throw "Blob '$ModelBlobName' não encontrado em '$storageAccount/$modelsContainer' (ou sem permissão 'Storage Blob Data Reader/Contributor' no Entra ID)."
        }
    } else {
        if (-not (Test-Path $localModel)) {
            throw "Modelo local não encontrado em '$localModel'. Coloque o arquivo ou use -SkipModelUpload se o blob já existir no Azure."
        }
        Write-Host "`n[1/4] Enviando '$ModelBlobName' para Azure Blob Storage via Entra ID (--auth-mode login)..." -ForegroundColor Cyan
        Invoke-Checked "az storage blob upload" {
            az storage blob upload `
                --account-name $storageAccount `
                --container-name $modelsContainer `
                --name $ModelBlobName `
                --file $localModel `
                --auth-mode login `
                --overwrite
        }
    }

    Write-Host "`n[2/4] Build e push da imagem do Backend ($backendImg)..." -ForegroundColor Cyan
    Invoke-Checked "docker build backend" { docker build --platform linux/amd64 -t $backendImg (Join-Path $repoDir "backend") }
    Invoke-Checked "docker push backend"  { docker push $backendImg }

    Write-Host "`n[3/4] Build e push da imagem do Frontend ($frontendImg)..." -ForegroundColor Cyan
    Invoke-Checked "docker build frontend" { docker build --platform linux/amd64 -t $frontendImg (Join-Path $repoDir "frontend") }
    Invoke-Checked "docker push frontend"  { docker push $frontendImg }

    # Persiste imagens em arquivo não sensível para impedir regressão ao placeholder em applies futuros
    $imagesTfvars = Join-Path $tfDir "images.auto.tfvars"
    @(
        "# Gerado por scripts/deploy.ps1 — referências de imagens ativas (sem segredos)"
        "backend_image   = `"$backendImg`""
        "frontend_image  = `"$frontendImg`""
        "model_blob_name = `"$ModelBlobName`""
    ) | Set-Content -Path $imagesTfvars -Encoding UTF8

    Write-Host "`n[4/4] Aplicando Terraform no Azure Container Apps..." -ForegroundColor Cyan
    Invoke-Checked "terraform apply" { terraform apply -input=false }

    Write-Host "`nDeploy concluído com sucesso! Outputs não sensíveis:" -ForegroundColor Green
    Invoke-Checked "terraform output frontend_url" { terraform output frontend_url }
    Invoke-Checked "terraform output backend_internal_fqdn" { terraform output backend_internal_fqdn }
    Invoke-Checked "terraform output budget_kill_switch_configured" { terraform output budget_kill_switch_configured }
}
finally {
    Pop-Location
}
