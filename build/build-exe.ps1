#requires -Version 5.1
<#
.SYNOPSIS
    Empacota installer.ps1 em executavel Windows (Fase 5).
.DESCRIPTION
    Requer modulo PS2EXE instalado:
    Install-Module ps2exe -Scope CurrentUser

    O .exe NAO embute os pacotes. Monte o kit com:
    scripts\preparar-kit-vm.ps1 -Destino C:\pcmflash-kit

    No cliente (admin):
    C:\pcmflash-kit\pcmflash-setup.exe -Interface scanmatik
.NOTES
    Documentacao: docs/OPERACAO.md (secao Empacotamento)
                docs/CHANGELOG.md
#>

param(
    [Parameter(Mandatory = $false)]
    [string]$ScriptPath,

    [Parameter(Mandatory = $false)]
    [string]$OutputPath,

    [Parameter(Mandatory = $false)]
    [string]$IconPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$here = $PSScriptRoot
if (-not $here) {
    $here = Split-Path -Parent $MyInvocation.MyCommand.Path
}
$root = Split-Path -Parent $here

if (-not $ScriptPath) {
    $ScriptPath = Join-Path $root 'installer.ps1'
}
if (-not $OutputPath) {
    $OutputPath = Join-Path $root 'pcmflash-setup.exe'
}

if (-not (Test-Path -LiteralPath $ScriptPath)) {
    Write-Error "Script nao encontrado: $ScriptPath"
    exit 1
}

if (-not (Get-Module -ListAvailable -Name ps2exe)) {
    Write-Host 'Modulo ps2exe ausente. Instalando para o usuario atual...'
    Install-Module ps2exe -Scope CurrentUser -Force -AllowClobber
}

if (-not (Get-Module -ListAvailable -Name ps2exe)) {
    Write-Error 'Modulo ps2exe nao instalado. Execute: Install-Module ps2exe -Scope CurrentUser'
    exit 1
}

Import-Module ps2exe -Force

$manifestPath = Join-Path $root 'manifest.json'
$version = '0.5.0.0'
if (Test-Path -LiteralPath $manifestPath) {
    $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($manifest.packageVersion) {
        $raw = [string]$manifest.packageVersion
        if ($raw -match '^(\d+)\.(\d+)\.(\d+)') {
            $version = "$($Matches[1]).$($Matches[2]).$($Matches[3]).0"
        }
    }
}

$ps2exeParams = @{
    inputFile    = $ScriptPath
    outputFile   = $OutputPath
    sta          = $true
    requireAdmin = $true
    title        = 'PCMflash Setup'
    description  = 'Instalador automatizado PCMflash'
    company      = 'Oficina Binaria'
    product      = 'PCMflash Setup'
    copyright    = 'Oficina Binaria'
    version      = $version
}

if ($IconPath -and (Test-Path -LiteralPath $IconPath)) {
    $ps2exeParams['iconFile'] = $IconPath
}

Write-Host "Gerando: $OutputPath (versao $version)"
Invoke-ps2exe @ps2exeParams

if (-not (Test-Path -LiteralPath $OutputPath)) {
    Write-Error 'Falha ao gerar executavel.'
    exit 1
}

function Get-PeSubsystem {
    param([string]$Path)
    $bytes = [IO.File]::ReadAllBytes($Path)
    $pe = [BitConverter]::ToInt32($bytes, 0x3C)
    return [int][BitConverter]::ToUInt16($bytes, $pe + 24 + 68)
}

$subsystem = Get-PeSubsystem -Path $OutputPath
# 3 = WINDOWS_CUI (console). 2 = WINDOWS_GUI (CMD nao espera e fecha na hora).
if ($subsystem -ne 3) {
    Write-Error "pcmflash-setup.exe saiu como GUI (subsystem $subsystem). Precisa ser console (3)."
    exit 1
}

$garantir = Join-Path $here 'garantir-certificado-oficina.ps1'
$cert = & $garantir
if (-not $cert) {
    Write-Error 'Certificado da oficina nao disponivel para assinar.'
    exit 1
}

Write-Host "Assinando $OutputPath ..."
$sig = $null
try {
    $sig = Set-AuthenticodeSignature -FilePath $OutputPath -Certificate $cert -HashAlgorithm SHA256 -TimestampServer 'http://timestamp.digicert.com'
}
catch {
    Write-Host "Timestamp indisponivel: $($_.Exception.Message)"
}
if (-not $sig -or -not $sig.SignerCertificate) {
    $sig = Set-AuthenticodeSignature -FilePath $OutputPath -Certificate $cert -HashAlgorithm SHA256
}

if (-not $sig -or -not $sig.SignerCertificate) {
    Write-Error 'Falha ao assinar o executavel.'
    exit 1
}

Write-Host "Assinatura: $($sig.Status) / $($sig.SignerCertificate.Subject)"
$item = Get-Item -LiteralPath $OutputPath
Write-Host "Executavel criado: $($item.FullName) ($($item.Length) bytes)"
exit 0
