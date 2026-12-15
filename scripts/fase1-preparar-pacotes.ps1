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
    'Scanmatik_2.21.22_Setup.exe' = 'C:\Users\bina1\Downloads\Scanmatik_2.21.22_Setup.zip'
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
    if ($src -match '\.zip$') {
        $unzip = Join-Path $env:TEMP ('pcmflash-' + $comp.file + '-unzip')
        if (Test-Path -LiteralPath $unzip) {
            Remove-Item -LiteralPath $unzip -Recurse -Force
        }
        New-Item -ItemType Directory -Path $unzip -Force | Out-Null
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [System.IO.Compression.ZipFile]::ExtractToDirectory($src, $unzip)
        $inner = Get-ChildItem -LiteralPath $unzip -Recurse -Filter $comp.file | Select-Object -First 1
        if (-not $inner) {
            Write-Warning "ZIP sem $($comp.file)"
            continue
        }
        Copy-Item -LiteralPath $inner.FullName -Destination $dest -Force
    }
    else {
        Copy-Item -LiteralPath $src -Destination $dest -Force
    }
    if ($comp.file -eq 'openport2_setup_1024820.exe') {
        $vi = [Diagnostics.FileVersionInfo]::GetVersionInfo($dest)
        if ("$($vi.ProductName)$($vi.FileDescription)" -match '(?i)synaptics') {
            Write-Host 'openport2: stub Synaptics detectado, extraindo NSIS interno...'
            $seven = @(
                "$env:ProgramFiles\7-Zip\7z.exe",
                "${env:ProgramFiles(x86)}\7-Zip\7z.exe"
            ) | Where-Object { Test-Path $_ } | Select-Object -First 1
            $peOut = Join-Path $env:TEMP 'openport2-pe-prep'
            if (Test-Path -LiteralPath $peOut) {
                Remove-Item -LiteralPath $peOut -Recurse -Force
            }
            if ($seven) {
                New-Item -ItemType Directory -Path $peOut -Force | Out-Null
                & $seven x -y -tPE "-o$peOut" $dest | Out-Null
                $inner = Join-Path $peOut '.rsrc\0\RCDATA\EXERESX'
                if (Test-Path -LiteralPath $inner) {
                    Copy-Item -LiteralPath $inner -Destination $dest -Force
                }
            }
        }
    }
    $hash = (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash.ToLower()
    $match = ($hash -eq $comp.sha256.ToLower())
    Write-Host "$($comp.file) -> $dest | hash OK: $match"
}

Write-Host "Pacotes prontos em: $packagesDir"
