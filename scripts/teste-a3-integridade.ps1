#requires -Version 5.1
<#
.SYNOPSIS
    Teste A3: corrompe 1 byte de GrdDrivers.exe e espera exit 21 antes de instalar.
.DESCRIPTION
    Copia packages/ para %TEMP%\pcmflash-a3-packages, altera 1 byte so de GrdDrivers.exe
    e executa o instalador com -Force (necessario nesta bancada porque detect ja e true).

    grd e o primeiro componente: a verificacao SHA-256 falha e o script sai com 21
    sem chamar o instalador real.

    NAO use -Force contra a pasta packages/ original.
.NOTES
    Documentacao: docs/TESTE-A1-VM.md, docs/MATRIZ-TESTES.md
#>
param(
    [switch]$SkipRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$root = Split-Path $PSScriptRoot -Parent
$srcDir = Join-Path $root 'packages'
$dstDir = Join-Path $env:TEMP 'pcmflash-a3-packages'
$installer = Join-Path $root 'installer.ps1'
$targetName = 'GrdDrivers.exe'

if (-not (Test-Path -LiteralPath (Join-Path $srcDir $targetName))) {
    Write-Error "Pacote ausente: $(Join-Path $srcDir $targetName). Execute scripts\fase1-preparar-pacotes.ps1."
    exit 1
}

if (Test-Path -LiteralPath $dstDir) {
    Remove-Item -LiteralPath $dstDir -Recurse -Force
}
New-Item -ItemType Directory -Path $dstDir -Force | Out-Null

Get-ChildItem -LiteralPath $srcDir -File | Where-Object { $_.Extension -eq '.exe' } | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $dstDir $_.Name) -Force
}

$corruptPath = Join-Path $dstDir $targetName
$bytes = [IO.File]::ReadAllBytes($corruptPath)
if ($bytes.Length -lt 1024) {
    Write-Error "Arquivo pequeno demais para corromper: $corruptPath"
    exit 1
}
$bytes[512] = $bytes[512] -bxor 0xFF
[IO.File]::WriteAllBytes($corruptPath, $bytes)

$origHash = (Get-FileHash -LiteralPath (Join-Path $srcDir $targetName) -Algorithm SHA256).Hash.ToLower()
$badHash = (Get-FileHash -LiteralPath $corruptPath -Algorithm SHA256).Hash.ToLower()
Write-Host "Copia corrompida em: $dstDir"
Write-Host "SHA-256 original : $origHash"
Write-Host "SHA-256 corrompido: $badHash"

if ($SkipRun) {
    Write-Host 'SkipRun: execute manualmente:'
    Write-Host "  .\installer.ps1 -Interface scanmatik -PackageDir `"$dstDir`" -Force"
    exit 0
}

Write-Host 'Executando instalador (esperado: exit 21)...'
& $installer -Interface scanmatik -PackageDir $dstDir -Force
$code = $LASTEXITCODE
Write-Host "A3 EXIT: $code"
if ($code -eq 21) {
    Write-Host 'A3 PASS: hash divergente bloqueou antes da instalacao.'
    exit 0
}

Write-Host 'A3 FAIL: esperado exit 21.'
exit $code
