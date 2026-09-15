#requires -Version 5.1
<#
.SYNOPSIS
    Garante o certificado de codigo da oficina no store do usuario e exporta o .cer publico.
.DESCRIPTION
    A chave privada fica so em Cert:\CurrentUser\My (nao vai para o repositorio).
    O .cer publico vai para certs\oficina-binaria-codesign.cer para o cliente confiar.
.OUTPUTS
    X509Certificate2
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$subject = 'CN=Oficina Binaria'
$here = $PSScriptRoot
if (-not $here) {
    $here = Split-Path -Parent $MyInvocation.MyCommand.Path
}
$root = Split-Path -Parent $here
$certsDir = Join-Path $root 'certs'
$cerPath = Join-Path $certsDir 'oficina-binaria-codesign.cer'

$cert = @(Get-ChildItem -Path 'Cert:\CurrentUser\My' -ErrorAction SilentlyContinue | Where-Object {
    $_.Subject -eq $subject -and
    $_.HasPrivateKey -and
    $_.NotAfter -gt (Get-Date)
}) | Select-Object -First 1

if (-not $cert) {
    Write-Host "Criando certificado de codigo: $subject"
    $cert = New-SelfSignedCertificate `
        -Type CodeSigningCert `
        -Subject $subject `
        -FriendlyName 'Oficina Binaria Code Signing' `
        -NotAfter (Get-Date).AddYears(10) `
        -CertStoreLocation 'Cert:\CurrentUser\My' `
        -HashAlgorithm SHA256
}

if (-not (Test-Path -LiteralPath $certsDir)) {
    New-Item -ItemType Directory -Path $certsDir -Force | Out-Null
}

Export-Certificate -Cert $cert -FilePath $cerPath -Force | Out-Null
Write-Host "Certificado publico: $cerPath"
Write-Host "Thumbprint: $($cert.Thumbprint)"

return $cert
