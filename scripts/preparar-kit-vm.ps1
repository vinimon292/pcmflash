#requires -Version 5.1
<#
.SYNOPSIS
    Copia o kit minimo do instalador para uma pasta (USB, ISO, compartilhamento).
.DESCRIPTION
    Destino recebe installer.ps1, manifest.json, packages/*.exe
    e pcmflash-setup.exe se ja tiver sido gerado (build\build-exe.ps1).
    Use essa pasta na VM/PC cliente.
.EXAMPLE
    .\scripts\preparar-kit-vm.ps1 -Destino D:\pcmflash-kit
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$Destino
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$root = Split-Path $PSScriptRoot -Parent
$packages = Join-Path $root 'packages'

if (-not (Test-Path -LiteralPath (Join-Path $packages 'GrdDrivers.exe'))) {
    Write-Error 'packages\GrdDrivers.exe ausente. Execute scripts\fase1-preparar-pacotes.ps1 primeiro.'
    exit 1
}

if (-not (Test-Path -LiteralPath $Destino)) {
    New-Item -ItemType Directory -Path $Destino -Force | Out-Null
}

$pkgDest = Join-Path $Destino 'packages'
if (-not (Test-Path -LiteralPath $pkgDest)) {
    New-Item -ItemType Directory -Path $pkgDest -Force | Out-Null
}

Copy-Item -LiteralPath (Join-Path $root 'installer.ps1') -Destination (Join-Path $Destino 'installer.ps1') -Force
Copy-Item -LiteralPath (Join-Path $root 'manifest.json') -Destination (Join-Path $Destino 'manifest.json') -Force
$manifest = Get-Content -LiteralPath (Join-Path $root 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($comp in $manifest.components) {
    $srcPkg = Join-Path $packages $comp.file
    if (Test-Path -LiteralPath $srcPkg) {
        Copy-Item -LiteralPath $srcPkg -Destination (Join-Path $pkgDest $comp.file) -Force
    }
    $payloadName = $null
    if ($comp.PSObject.Properties.Name -contains 'payloadDir') {
        $payloadName = [string]$comp.payloadDir
    }
    if ($payloadName) {
        $payloadSrc = Join-Path $packages $payloadName
        if (Test-Path -LiteralPath $payloadSrc) {
            $payloadDest = Join-Path $pkgDest $payloadName
            if (Test-Path -LiteralPath $payloadDest) {
                Remove-Item -LiteralPath $payloadDest -Recurse -Force
            }
            Copy-Item -LiteralPath $payloadSrc -Destination $payloadDest -Recurse -Force
            Write-Host "Incluiu payload $payloadName"
        }
    }
}

$exeSrc = Join-Path $root 'pcmflash-setup.exe'
if (Test-Path -LiteralPath $exeSrc) {
    Copy-Item -LiteralPath $exeSrc -Destination (Join-Path $Destino 'pcmflash-setup.exe') -Force
    Write-Host 'Incluiu pcmflash-setup.exe'
}

$cerSrc = Join-Path $root 'certs\oficina-binaria-codesign.cer'
if (Test-Path -LiteralPath $cerSrc) {
    Copy-Item -LiteralPath $cerSrc -Destination (Join-Path $Destino 'oficina-binaria-codesign.cer') -Force
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'confiar-certificado-oficina.ps1') -Destination (Join-Path $Destino 'confiar-certificado-oficina.ps1') -Force
    Write-Host 'Incluiu certificado e confiar-certificado-oficina.ps1'
}

Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'iniciar-kit.cmd') -Destination (Join-Path $Destino 'iniciar-kit.cmd') -Force
Copy-Item -LiteralPath (Join-Path $root 'PASSO-A-PASSO.txt') -Destination (Join-Path $Destino 'PASSO-A-PASSO.txt') -Force

Get-ChildItem -LiteralPath $Destino -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
    Unblock-File -LiteralPath $_.FullName -ErrorAction SilentlyContinue
}

$zipName = (Split-Path -Leaf $Destino) + '.zip'
$zipTargets = @(
    (Join-Path (Split-Path -Parent $Destino) $zipName),
    (Join-Path $root $zipName)
) | Select-Object -Unique

$zipCriado = $null
foreach ($zipPath in $zipTargets) {
    try {
        if (Test-Path -LiteralPath $zipPath) {
            Remove-Item -LiteralPath $zipPath -Force -ErrorAction Stop
        }
        Compress-Archive -Path (Join-Path $Destino '*') -DestinationPath $zipPath -Force -ErrorAction Stop
        $zipCriado = $zipPath
        Write-Host "ZIP para enviar ao cliente: $zipPath"
        break
    }
    catch {
        Write-Host "Nao foi possivel gravar $zipPath"
    }
}
if (-not $zipCriado) {
    Write-Error 'Falha ao gerar ZIP do kit.'
    exit 1
}

Write-Host "Kit pronto em: $Destino"
Write-Host 'No cliente: extraia o ZIP em C:\pcmflash-kit e leia PASSO-A-PASSO.txt'
Write-Host '  Clique duas vezes em iniciar-kit.cmd e aceite o UAC'

$localKit = Join-Path $root 'pcmflash-kit'
if ((Test-Path -LiteralPath $localKit) -and ((Resolve-Path -LiteralPath $localKit).Path -ne (Resolve-Path -LiteralPath $Destino).Path)) {
    foreach ($name in @('pcmflash-setup.exe', 'iniciar-kit.cmd', 'PASSO-A-PASSO.txt', 'installer.ps1', 'manifest.json', 'confiar-certificado-oficina.ps1', 'oficina-binaria-codesign.cer')) {
        $src = Join-Path $Destino $name
        if (Test-Path -LiteralPath $src) {
            Copy-Item -LiteralPath $src -Destination (Join-Path $localKit $name) -Force
        }
    }
    $srcPkg = Join-Path $Destino 'packages'
    $dstPkg = Join-Path $localKit 'packages'
    if (Test-Path -LiteralPath $srcPkg) {
        if (-not (Test-Path -LiteralPath $dstPkg)) {
            New-Item -ItemType Directory -Path $dstPkg -Force | Out-Null
        }
        Copy-Item -LiteralPath (Join-Path $srcPkg '*') -Destination $dstPkg -Recurse -Force
    }
    Write-Host "Tambem atualizou a pasta local: $localKit"
}
