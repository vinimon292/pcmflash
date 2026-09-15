#requires -Version 5.1
<#
.SYNOPSIS
    Copia instaladores para packages/ conforme manifest.json.
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$root = Split-Path $PSScriptRoot -Parent
$packagesDir = Join-Path $root 'packages'
$manifest = Get-Content (Join-Path $root 'manifest.json') -Raw | ConvertFrom-Json

$sources = @{
    'GrdDrivers.exe'              = 'C:\Users\bina1\Desktop\PCMFLASH\GrdDrivers.exe'
    'Scanmatik_2.21.21_Setup.exe' = 'C:\Users\bina1\Downloads\Scanmatik_2.21.21_Setup.exe\Scanmatik_2.21.21_Setup.exe'
    'pcmflash-1.2.0.exe'          = 'C:\Users\bina1\Documents\MEGA\PCMFLASH\pcmflash-1.2.0.exe'
    'openport2_setup_1024820.exe' = 'C:\Users\bina1\Downloads\openport2_setup_1024820.exe'
}

if (-not (Test-Path $packagesDir)) {
    New-Item -ItemType Directory -Path $packagesDir -Force | Out-Null
}

foreach ($comp in $manifest.components) {
    $dest = Join-Path $packagesDir $comp.file
    $src = $sources[$comp.file]
    if (-not $src -or -not (Test-Path -LiteralPath $src)) {
        Write-Warning "Origem ausente para $($comp.file)"
        continue
    }
    Copy-Item -LiteralPath $src -Destination $dest -Force
    $hash = (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash.ToLower()
    $match = ($hash -eq $comp.sha256.ToLower())
    Write-Host "$($comp.file) -> $dest | hash OK: $match"
}

Write-Host "Pacotes prontos em: $packagesDir"
