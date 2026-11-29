<#
.SYNOPSIS
    Script transparente de upload do modelo para Azure Blob, build/push no GHCR (grátis) e deploy via Terraform no Azure.

.EXAMPLE
    # 1. Bootstrap (cria Resource Group, Blob Storage, Container Apps placeholder e Kill-Switch de US$ 2):
    .\scripts\deploy.ps1 -Bootstrap

    # 2. Upload do modelo.keras + Build/Push grátis no GHCR + Deploy real:
    .\scripts\deploy.ps1 -GithubUser "viniciusscience" -Tag "v1.0.0"
#>

[CmdletBinding()]
param(
    [string]$GithubUser = "viniciusscience",
    [string]$Tag = "v1.0.0",
    [switch]$Bootstrap,
    [switch]$PlanOnly,
    [switch]$SkipModelUpload
)

$ErrorActionPreference = "Stop"

$tfDir   = Resolve-Path (Join-Path $PSScriptRoot "..")
$repoDir = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")

if (-not (Test-Path (Join-Path $tfDir "terraform.tfvars"))) {
    Write-Error "Arquivo 'infra/terraform-azure/terraform.tfvars' não encontrado. Copie 'terraform.tfvars.example' para 'terraform.tfvars' e preencha subscription_id e alert_email."
}

Push-Location $tfDir
try {
    terraform init -upgrade

    if ($Bootstrap) {
        Write-Host "`n[1/1] Executando bootstrap da infraestrutura no Azure..." -ForegroundColor Cyan
        if ($PlanOnly) { terraform plan } else { terraform apply }
        return
    }

    $storageAccount = (terraform output -raw storage_account_name 2>$null)
    $modelsContainer = (terraform output -raw models_container_name 2>$null)
    if (-not $storageAccount) {
        Write-Error "Infraestrutura base ainda não existe. Rode primeiro: .\scripts\deploy.ps1 -Bootstrap"
    }

    $ghUser = $GithubUser.ToLower()
    $backendImg  = "ghcr.io/$ghUser/fishid-studio-backend:$Tag"
    $frontendImg = "ghcr.io/$ghUser/fishid-studio-frontend:$Tag"

    if ($PlanOnly) {
        Write-Host "`n[PlanOnly] Plano Terraform com imagens GHCR (US$ 0):" -ForegroundColor Yellow
        Write-Host "  Backend : $backendImg"
        Write-Host "  Frontend: $frontendImg`n"
        terraform plan -var="backend_image=$backendImg" -var="frontend_image=$frontendImg"
        return
    }

    $localModel = Join-Path $repoDir "backend\models\modelo.keras"
    if (-not $SkipModelUpload -and (Test-Path $localModel)) {
        Write-Host "`n[1/4] Enviando modelo.keras para Azure Blob Storage privado ($storageAccount/$modelsContainer)..." -ForegroundColor Cyan
        az storage blob upload `
            --account-name $storageAccount `
            --container-name $modelsContainer `
            --name "modelo.keras" `
            --file $localModel `
            --auth-mode key `
            --overwrite
    }

    Write-Host "`n[2/4] Build e push da imagem leve do Backend no GHCR ($backendImg)..." -ForegroundColor Cyan
    docker build -t $backendImg (Join-Path $repoDir "backend")
    docker push $backendImg

    Write-Host "`n[3/4] Build e push da imagem do Frontend no GHCR ($frontendImg)..." -ForegroundColor Cyan
    docker build -t $frontendImg (Join-Path $repoDir "frontend")
    docker push $frontendImg

    Write-Host "`n[4/4] Aplicando Terraform no Azure Container Apps..." -ForegroundColor Cyan
    terraform apply -var="backend_image=$backendImg" -var="frontend_image=$frontendImg"

    Write-Host "`nDeploy concluído! URLs e dados DNS para fishid.tech:" -ForegroundColor Green
    terraform output frontend_url
    terraform output backend_url
    terraform output frontend_fqdn
    terraform output custom_domain_verification_id
    terraform output budget_kill_switch_active
}
finally {
    Pop-Location
}
