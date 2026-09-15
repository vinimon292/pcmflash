#requires -Version 5.1
Set-StrictMode -Version Latest

$files = @{
    'GrdDrivers.exe'              = 'C:\Users\bina1\Desktop\PCMFLASH\GrdDrivers.exe'
    'Scanmatik_2.21.21_Setup.exe' = 'C:\Users\bina1\Downloads\Scanmatik_2.21.21_Setup.exe\Scanmatik_2.21.21_Setup.exe'
    'pcmflash-1.4.8.exe'          = 'C:\Users\bina1\Downloads\pcmflash-1.4.8\pcmflash-1.4.8.exe'
    'openport2_setup_1024820.exe' = 'C:\Users\bina1\Downloads\openport2_setup_1024820.exe'
}

$outDir = Join-Path (Split-Path $PSScriptRoot -Parent) 'docs\fase1'
$result = @{ hashes = @{}; strings = @{} }

foreach ($name in ($files.Keys | Sort-Object)) {
    $path = $files[$name]
    if (-not (Test-Path -LiteralPath $path)) {
        Write-Warning "Ausente: $path"
        continue
    }

    $result.hashes[$name] = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLower()

    $bytes = [IO.File]::ReadAllBytes($path)
    $text = [Text.Encoding]::ASCII.GetString($bytes)
    $matches = [regex]::Matches($text, '(?i)(/install|/uninstall|/quiet|/silent|/verysilent|/suppressmsgboxes|/norestart|/passive)[^\x00-\x1f\x7f-\xff]{0,20}')
    $result.strings[$name] = @($matches | ForEach-Object { $_.Value.Trim() } | Sort-Object -Unique)

    Write-Host "=== $name ==="
    Write-Host "SHA256: $($result.hashes[$name])"
    Write-Host "Strings:"
    $result.strings[$name] | ForEach-Object { Write-Host "  $_" }
}

$outFile = Join-Path $outDir ("installer-probe_{0}.json" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
$result | ConvertTo-Json -Depth 5 | Set-Content -Path $outFile -Encoding UTF8
Write-Host "Salvo: $outFile"
