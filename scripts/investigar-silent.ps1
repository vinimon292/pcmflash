#requires -Version 5.1
<#
.SYNOPSIS
    Extrai strings Inno/Burn dos instaladores (somente leitura).
.EXAMPLE
    .\scripts\investigar-silent.ps1
    .\scripts\investigar-silent.ps1 -ExePath 'C:\Users\bina1\Downloads\pcmflash-1.4.8\pcmflash-1.4.8.exe'
#>
[CmdletBinding()]
param(
    [string]$ExePath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$root = Split-Path $PSScriptRoot -Parent
$outDir = Join-Path $root 'docs\fase1'

$defaultSources = [ordered]@{
    'GrdDrivers.exe'              = 'C:\Users\bina1\Desktop\PCMFLASH\GrdDrivers.exe'
    'Scanmatik_2.21.21_Setup.exe' = 'C:\Users\bina1\Downloads\Scanmatik_2.21.21_Setup.exe\Scanmatik_2.21.21_Setup.exe'
    'pcmflash-1.4.8.exe'          = 'C:\Users\bina1\Downloads\pcmflash-1.4.8\pcmflash-1.4.8.exe'
    'openport2_setup_1024820.exe' = 'C:\Users\bina1\Downloads\openport2_setup_1024820.exe'
}

function Get-TextHits {
    param(
        [string]$Path,
        [string]$Pattern,
        [int]$Max = 40
    )

    $bytes = [IO.File]::ReadAllBytes($Path)
    $ascii = [Text.Encoding]::ASCII.GetString($bytes)
    $uni = [Text.Encoding]::Unicode.GetString($bytes)
    $hits = New-Object System.Collections.Generic.HashSet[string]
    foreach ($text in @($ascii, $uni)) {
        foreach ($m in [regex]::Matches($text, $Pattern)) {
            $v = ($m.Value -replace '[^\x20-\x7e]', ' ').Trim()
            if ($v.Length -ge 3 -and $v.Length -le 90) {
                [void]$hits.Add($v)
            }
        }
    }
    return @($hits | Sort-Object | Select-Object -First $Max)
}

$files = [ordered]@{}
if ($ExePath) {
    if (-not (Test-Path -LiteralPath $ExePath)) {
        throw "Arquivo ausente: $ExePath"
    }
    $files[(Split-Path -Leaf $ExePath)] = $ExePath
}
else {
    foreach ($name in $defaultSources.Keys) {
        $src = $defaultSources[$name]
        $pkg = Join-Path $root "packages\$name"
        if (Test-Path -LiteralPath $pkg) {
            $files[$name] = $pkg
        }
        elseif (Test-Path -LiteralPath $src) {
            $files[$name] = $src
        }
        else {
            Write-Warning "Ausente: $name"
        }
    }
}

$result = @{ hashes = @{}; strings = @{} }

foreach ($name in $files.Keys) {
    $path = $files[$name]
    $result.hashes[$name] = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLower()
    $result.strings[$name] = @{
        motor = @(Get-TextHits -Path $path -Pattern '(?i)(Inno Setup Setup Data[^\x00]{0,24}|WixBurn|Burn v|Nullsoft)')
        args  = @(Get-TextHits -Path $path -Pattern '(?i)(/VERYSILENT|/SILENT|/SUPPRESSMSGBOXES|/NORESTART|/SP-|/DIR=|/LOG|/quiet|/passive|/repair|/uninstall|/log:|-quiet|-repair|-uninstall)')
    }

    Write-Host "=== $name ==="
    Write-Host "SHA256: $($result.hashes[$name])"
    Write-Host "Motor:"
    $result.strings[$name].motor | ForEach-Object { Write-Host "  $_" }
    Write-Host "Args:"
    $result.strings[$name].args | ForEach-Object { Write-Host "  $_" }
}

if (-not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}

$outFile = Join-Path $outDir ("silent-probe_{0}.json" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
$result | ConvertTo-Json -Depth 6 | Set-Content -Path $outFile -Encoding UTF8
Write-Host "Salvo: $outFile"
