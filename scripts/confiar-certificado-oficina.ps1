#requires -Version 5.1
<#
.SYNOPSIS
    Instala o certificado publico da oficina e remove a marca de internet do kit.
.DESCRIPTION
    Precisa de admin. Elimina o alerta SmartScreen do pcmflash-setup.exe assinado
    neste computador. O UAC de administrador continua (o setup precisa dele).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$KitRoot
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Error 'Execute como administrador.'
    exit 10
}

if (-not $KitRoot) {
    $KitRoot = Split-Path -Parent $PSScriptRoot
    if (-not (Test-Path -LiteralPath (Join-Path $KitRoot 'oficina-binaria-codesign.cer'))) {
        if ($PSScriptRoot) {
            $KitRoot = $PSScriptRoot
        }
    }
    if ($MyInvocation.MyCommand.Path) {
        $here = Split-Path -Parent $MyInvocation.MyCommand.Path
        if (Test-Path -LiteralPath (Join-Path $here 'oficina-binaria-codesign.cer')) {
            $KitRoot = $here
        }
        elseif (Test-Path -LiteralPath (Join-Path (Split-Path $here -Parent) 'certs\oficina-binaria-codesign.cer')) {
            $KitRoot = Split-Path $here -Parent
        }
    }
}

$cerCandidates = @(
    (Join-Path $KitRoot 'oficina-binaria-codesign.cer'),
    (Join-Path $KitRoot 'certs\oficina-binaria-codesign.cer')
)
$cerPath = $cerCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $cerPath) {
    Write-Error "Certificado publico nao encontrado em $KitRoot"
    exit 1
}

$incoming = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2 $cerPath
$stores = @('Cert:\LocalMachine\TrustedPublisher', 'Cert:\LocalMachine\Root')
foreach ($storePath in $stores) {
    $exists = @(Get-ChildItem -Path $storePath -ErrorAction SilentlyContinue | Where-Object {
        $_.Thumbprint -eq $incoming.Thumbprint
    })
    if ($exists.Count -gt 0) {
        Write-Host "Ja confiavel: $storePath"
        continue
    }
    Import-Certificate -FilePath $cerPath -CertStoreLocation $storePath | Out-Null
    Write-Host "Importado: $storePath"
}

Get-ChildItem -LiteralPath $KitRoot -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
    Unblock-File -LiteralPath $_.FullName -ErrorAction SilentlyContinue
}
Write-Host "Arquivos do kit desbloqueados (marca de internet removida)."
Write-Host "Thumbprint: $($incoming.Thumbprint)"
Write-Host 'Pronto. O pcmflash-setup.exe assinado nao deve mais mostrar SmartScreen neste PC.'
exit 0
