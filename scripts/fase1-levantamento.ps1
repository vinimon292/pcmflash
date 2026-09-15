#requires -Version 5.1
# Levantamento Fase 1 — exporta JSON para docs/fase1/
param(
    [string]$OutputDir = (Join-Path (Split-Path $PSScriptRoot -Parent) 'docs\fase1')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Continue'

if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

$report = @{
    timestamp = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss')
    j2534     = @()
    uninstall = @()
    drivers   = @()
    services  = @()
    files     = @()
    pnp       = @()
}

# J2534
$j2534Base = 'HKLM:\SOFTWARE\WOW6432Node\PassThruSupport.04.04'
if (Test-Path $j2534Base) {
    Get-ChildItem $j2534Base | ForEach-Object {
        $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
        $report.j2534 += @{
            vendor          = $_.PSChildName
            functionLibrary = [string]$p.FunctionLibrary
            dllExists       = if ($p.FunctionLibrary) { Test-Path $p.FunctionLibrary } else { $false }
            name            = [string]$p.Name
        }
    }
}

# Uninstall registry
$patterns = 'Grd|Guardant|Scanmatik|PCM|Tactrix|Openport|OpenPort|Aktiv'
$uninstallPaths = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
foreach ($glob in $uninstallPaths) {
    Get-ChildItem $glob -ErrorAction SilentlyContinue | ForEach-Object {
        $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
        if ($p.DisplayName -and ($p.DisplayName -match $patterns)) {
            $report.uninstall += @{
                displayName          = [string]$p.DisplayName
                displayVersion       = [string]$p.DisplayVersion
                publisher            = [string]$p.Publisher
                uninstallString      = [string]$p.UninstallString
                quietUninstallString = [string]$p.QuietUninstallString
                registryPath         = $_.PSPath
            }
        }
    }
}

# pnputil drivers relevantes
$pnputilOut = & pnputil /enum-drivers 2>&1 | Out-String
$driverPatterns = 'grd|guardant|scanmatik|tactrix|openport|passthru'
$blocks = $pnputilOut -split '(?=Nome Publicado:)'
foreach ($block in $blocks) {
    if ($block -match '(?i)(grd|guardant|scanmatik|tactrix|openport)') {
        $orig = if ($block -match 'Nome Original:\s+(\S+)') { $Matches[1] } else { $null }
        $prov = if ($block -match 'Nome do Provedor:\s+(.+)') { $Matches[1].Trim() } else { $null }
        $cls  = if ($block -match 'Nome da Classe:\s+(.+)') { $Matches[1].Trim() } else { $null }
        $report.drivers += @{
            originalName = $orig
            providerName = $prov
            className    = $cls
        }
    }
}

# Services
Get-Service -ErrorAction SilentlyContinue | Where-Object {
    $_.DisplayName -match $patterns -or $_.Name -match $patterns
} | ForEach-Object {
    $report.services += @{
        name        = $_.Name
        displayName = $_.DisplayName
        status      = $_.Status.ToString()
    }
}

# Known file paths
$fileCandidates = @(
    'C:\Program Files\Scanmatik\Scanmatik.exe',
    'C:\Program Files (x86)\Scanmatik\Scanmatik.exe',
    'C:\Program Files\PCMflash\PCMflash.exe',
    'C:\Program Files (x86)\PCMflash\PCMflash.exe',
    'C:\Program Files\Tactrix\OpenPort 2.0\OpenPort.exe',
    'C:\Program Files (x86)\Tactrix\OpenPort 2.0\OpenPort.exe',
    'C:\Windows\System32\drivers\grdusb.sys',
    'C:\Windows\System32\drivers\grdkey.sys'
)
foreach ($f in $fileCandidates) {
    if (Test-Path $f) {
        $item = Get-Item $f
        $report.files += @{
            path        = $f
            version     = if ($item.VersionInfo.FileVersion) { $item.VersionInfo.FileVersion } else { $null }
            companyName = $item.VersionInfo.CompanyName
        }
    }
}

# PnP devices
$pnpPatterns = 'Scanmatik|Guardant|Tactrix|Openport|VehiclePassThru|VID_20A2|VID_0403|VID_0A89'
Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object {
    ($_.FriendlyName -and ($_.FriendlyName -match $pnpPatterns)) -or
    ($_.InstanceId -match 'VID_20A2|VID_0403|VID_0A89')
} | ForEach-Object {
    $report.pnp += @{
        friendlyName = $_.FriendlyName
        instanceId   = $_.InstanceId
        hardwareId   = if ($_.HardwareID) { @($_.HardwareID) } else { @() }
        status       = $_.Status
        problem      = $_.Problem
        class        = $_.Class
    }
}

# Search GrdDrivers.exe / installers on common paths
$searchRoots = @(
    'C:\Users\bina1\Documents',
    'C:\Users\bina1\Downloads',
    'C:\Users\bina1\Desktop'
)
$installerNames = @('GrdDrivers.exe', '*Scanmatik*Setup*.exe', '*PCMflash*.exe', '*Openport*.exe', '*OpenPort*.exe')
foreach ($root in $searchRoots) {
    if (-not (Test-Path $root)) { continue }
    foreach ($pattern in $installerNames) {
        Get-ChildItem -Path $root -Filter $pattern -Recurse -ErrorAction SilentlyContinue -Depth 4 | Select-Object -First 5 | ForEach-Object {
            $report.files += @{
                path   = $_.FullName
                size   = $_.Length
                isInstallerCandidate = $true
            }
        }
    }
}

$outFile = Join-Path $OutputDir ("levantamento_{0}.json" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
$report | ConvertTo-Json -Depth 8 | Set-Content -Path $outFile -Encoding UTF8
Write-Host "Relatorio salvo: $outFile"
Write-Host "J2534 vendors: $(($report.j2534 | ForEach-Object { $_.vendor }) -join ', ')"
Write-Host "Uninstall entries: $($report.uninstall.Count)"
Write-Host "PnP entries: $($report.pnp.Count)"
