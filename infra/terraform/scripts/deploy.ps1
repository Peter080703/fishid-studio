<#
.SYNOPSIS
    Script transparente de build, upload do modelo para GCS, push Docker e deploy via Terraform.

.EXAMPLE
    # 1. Apenas ver o plano (não altera nada na nuvem):
    .\scripts\deploy.ps1 -PlanOnly

    # 2. Bootstrap inicial (cria Artifact Registry, Bucket GCS, Kill-Switch e Cloud Run placeholder):
    .\scripts\deploy.ps1 -Bootstrap

    # 3. Upload do modelo.keras para o GCS + Build/Push das imagens leves + Deploy real:
    .\scripts\deploy.ps1 -Tag "v1.0.0"
#>

[CmdletBinding()]
param(
    [string]$Tag = "latest",
    [switch]$Bootstrap,
    [switch]$PlanOnly,
    [switch]$SkipModelUpload
)

$ErrorActionPreference = "Stop"

$tfDir   = Resolve-Path (Join-Path $PSScriptRoot "..")
$repoDir = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")

if (-not (Test-Path (Join-Path $tfDir "terraform.tfvars"))) {
    Write-Error "Arquivo 'infra/terraform/terraform.tfvars' não encontrado. Copie 'terraform.tfvars.example' para 'terraform.tfvars' e preencha seu project_id."
}

Push-Location $tfDir
try {
    terraform init -upgrade

    if ($Bootstrap) {
        Write-Host "`n[1/1] Executando bootstrap da infraestrutura no GCP..." -ForegroundColor Cyan
        if ($PlanOnly) {
            terraform plan
        } else {
            terraform apply
        }
        return
    }

    $registryUrl = (terraform output -raw artifact_registry_url 2>$null)
    $modelGcsUri = (terraform output -raw model_gcs_uri 2>$null)
    if (-not $registryUrl) {
        Write-Error "Artifact Registry ainda não existe. Rode primeiro: .\scripts\deploy.ps1 -Bootstrap"
    }

    $region      = ($registryUrl -split "-docker\.pkg\.dev")[0]
    $backendImg  = "$registryUrl/backend:$Tag"
    $frontendImg = "$registryUrl/frontend:$Tag"

    if ($PlanOnly) {
        Write-Host "`n[PlanOnly] Visualizando plano Terraform com imagens:" -ForegroundColor Yellow
        Write-Host "  Backend : $backendImg"
        Write-Host "  Frontend: $frontendImg"
        Write-Host "  Modelo  : $modelGcsUri`n"
        terraform plan -var="backend_image=$backendImg" -var="frontend_image=$frontendImg"
        return
    }

    $localModel = Join-Path $repoDir "backend\models\modelo.keras"
    if (-not $SkipModelUpload -and (Test-Path $localModel) -and $modelGcsUri) {
        Write-Host "`n[1/5] Enviando modelo.keras para o bucket GCS (Always Free 5 GB): $modelGcsUri..." -ForegroundColor Cyan
        gcloud storage cp $localModel $modelGcsUri
    } else {
        Write-Host "`n[1/5] Upload do modelo ignorado (use -SkipModelUpload ou coloque backend/models/modelo.keras)." -ForegroundColor Yellow
    }

    Write-Host "`n[2/5] Configurando autenticação do Docker no Artifact Registry ($region)..." -ForegroundColor Cyan
    gcloud auth configure-docker "$region-docker.pkg.dev" --quiet

    Write-Host "`n[3/5] Build e push da imagem leve do Backend ($backendImg)..." -ForegroundColor Cyan
    docker build -t $backendImg (Join-Path $repoDir "backend")
    docker push $backendImg

    Write-Host "`n[4/5] Build e push da imagem do Frontend ($frontendImg)..." -ForegroundColor Cyan
    docker build -t $frontendImg (Join-Path $repoDir "frontend")
    docker push $frontendImg

    Write-Host "`n[5/5] Aplicando Terraform com as novas imagens no Cloud Run..." -ForegroundColor Cyan
    terraform apply -var="backend_image=$backendImg" -var="frontend_image=$frontendImg"

    Write-Host "`nDeploy concluído! URLs de teste:" -ForegroundColor Green
    terraform output frontend_url
    terraform output backend_url
    terraform output budget_kill_switch_active
}
finally {
    Pop-Location
}
