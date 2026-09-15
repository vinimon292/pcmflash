#requires -Version 5.1
<#
.SYNOPSIS
    Instalador automatizado PCMflash para estacoes Windows.
.DESCRIPTION
    Prepara a estacao instalando GrdDrivers, driver de interface J2534 e PCMflash
    em ordem deterministica, com validacao e log diagnosticavel.
.NOTES
    Especificacao : PCMFlash-Escopo.md
    Documentacao  : README.md, docs/INDICE-DOCUMENTACAO.md, docs/OPERACAO.md
    Versao        : v0.1 (Entrega 1)
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [ValidateSet('tactrix', 'scanmatik', 'both')]
    [string]$Interface,

    [Parameter(Mandatory = $false)]
    [string]$ManifestPath = '',

    [Parameter(Mandatory = $false)]
    [string]$SourceUri,

    [Parameter(Mandatory = $false)]
    [string]$LogPath = 'C:\ProgramData\OficinaBinaria\pcmflash-setup',

    [Parameter(Mandatory = $false)]
    [switch]$Force,

    [Parameter(Mandatory = $false)]
    [switch]$DryRun,

    [Parameter(Mandatory = $false)]
    [switch]$Rollback,

    [Parameter(Mandatory = $false)]
    [switch]$SkipAvExclusion,

    [Parameter(Mandatory = $false)]
    [string]$PackageDir
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

#region Constantes

$script:StateFileName = 'state.json'
$script:SetupDataDir = 'C:\ProgramData\OficinaBinaria\pcmflash-setup'
$script:TranscriptStarted = $false
$script:LogFilePath = $null
$script:RebootPending = $false
$script:EnvironmentInventory = $null
$script:Manifest = $null
$script:DownloadDir = $null
$script:PendingExitCode = $null
$script:AvExclusionFailed = $false
$script:KitRoot = $null

$script:InstallExitCodes = @{
    'grd'       = 30
    'tactrix'   = 31
    'scanmatik' = 32
    'pcmflash'  = 33
}

$script:ValidateExitCodes = @{
    'grd'       = 40
    'tactrix'   = 41
    'scanmatik' = 41
    'pcmflash'  = 45
}

#endregion

#region Logging

function Write-SetupLog {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('INFO', 'WARN', 'ERROR')]
        [string]$Level,

        [Parameter(Mandatory = $false)]
        [string]$Component = 'SETUP',

        [Parameter(Mandatory = $true)]
        [string]$Message
    )

    $timestamp = Get-Date -Format 'yyyy-MM-ddTHH:mm:ss'
    $line = "[$timestamp] [$Level] [$Component] $Message"
    Write-Host $line

    if ($script:LogFilePath -and -not $script:TranscriptStarted) {
        Add-Content -Path $script:LogFilePath -Value $line -Encoding UTF8
    }
}

function Start-SetupLogging {
    $effectiveLogPath = $LogPath
    try {
        if (-not (Test-Path -LiteralPath $effectiveLogPath)) {
            New-Item -ItemType Directory -Path $effectiveLogPath -Force | Out-Null
        }
    }
    catch {
        $effectiveLogPath = $env:TEMP
        Write-Warning "Nao foi possivel criar LogPath '$LogPath'. Usando TEMP: $effectiveLogPath"
    }

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $script:LogFilePath = Join-Path $effectiveLogPath "pcmflash-setup_$stamp.log"

    Start-Transcript -Path $script:LogFilePath -Append | Out-Null
    $script:TranscriptStarted = $true
    Write-SetupLog -Level 'INFO' -Message "Log iniciado: $($script:LogFilePath)"
}

function Stop-SetupLogging {
    if ($script:TranscriptStarted) {
        try {
            Stop-Transcript | Out-Null
        }
        catch {
            # Transcript ja encerrado
        }
        $script:TranscriptStarted = $false
    }
}

#endregion

#region Exit helpers

function Exit-Setup {
    param(
        [Parameter(Mandatory = $true)]
        [int]$ExitCode,

        [Parameter(Mandatory = $false)]
        [string]$Component = 'SETUP',

        [Parameter(Mandatory = $false)]
        [string]$Stage = '',

        [Parameter(Mandatory = $false)]
        [string]$Cause = '',

        [Parameter(Mandatory = $false)]
        [string]$Action = ''
    )

    if ($ExitCode -ne 0) {
        $parts = @("Codigo de saida: $ExitCode")
        if ($Component) { $parts += "Componente: $Component" }
        if ($Stage) { $parts += "Etapa: $Stage" }
        if ($Cause) { $parts += "Causa provavel: $Cause" }
        if ($Action) { $parts += "Acao sugerida: $Action" }
        Write-SetupLog -Level 'ERROR' -Component $Component -Message ($parts -join ' | ')
    }

    $script:PendingExitCode = $ExitCode
    Stop-SetupLogging
    Wait-SetupWindowClose
    exit $ExitCode
}

function Test-RunningAsCompiledExe {
    try {
        $main = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $name = [IO.Path]::GetFileNameWithoutExtension($main)
        return ($name -and $name -notmatch '(?i)^powershell')
    }
    catch {
        return $false
    }
}

function Wait-SetupWindowClose {
    if (-not (Test-RunningAsCompiledExe)) {
        return
    }
    try {
        Write-Host ''
        Write-Host 'Pressione Enter para fechar...'
        [void][Console]::ReadLine()
    }
    catch {
    }
}

#endregion

#region Utilitarios

function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-PowerShellVersion {
    $major = $PSVersionTable.PSVersion.Major
    $minor = $PSVersionTable.PSVersion.Minor
    if ($major -lt 5 -or ($major -eq 5 -and $minor -lt 1)) {
        return $false
    }
    return $true
}

function Test-HasTodoValue {
    param(
        [Parameter(Mandatory = $true)]
        $Object
    )

    if ($null -eq $Object) {
        return $false
    }

    if ($Object -is [string]) {
        if ($Object -match '(?i)^TODO') {
            return $true
        }
        if ($Object -match 'TODO-') {
            return $true
        }
        return $false
    }

    if ($Object -is [System.Collections.IDictionary]) {
        foreach ($key in $Object.Keys) {
            if (Test-HasTodoValue -Object $Object[$key]) {
                return $true
            }
        }
        return $false
    }

    if ($Object -is [System.Collections.IEnumerable] -and -not ($Object -is [string])) {
        foreach ($item in $Object) {
            if (Test-HasTodoValue -Object $item) {
                return $true
            }
        }
        return $false
    }

    if ($Object -is [PSCustomObject]) {
        foreach ($prop in $Object.PSObject.Properties) {
            if (Test-HasTodoValue -Object $prop.Value) {
                return $true
            }
        }
    }

    return $false
}

function Get-ManifestTodoFields {
    param(
        [Parameter(Mandatory = $true)]
        $Object,

        [Parameter(Mandatory = $false)]
        [string]$Path = ''
    )

    $results = @()

    if ($null -eq $Object) {
        return $results
    }

    if ($Object -is [string]) {
        if ($Object -match '(?i)^TODO' -or $Object -match 'TODO-') {
            $results += $Path
        }
        return $results
    }

    if ($Object -is [System.Collections.IDictionary]) {
        foreach ($key in $Object.Keys) {
            $childPath = if ($Path) { "$Path.$key" } else { [string]$key }
            $results += Get-ManifestTodoFields -Object $Object[$key] -Path $childPath
        }
        return $results
    }

    if ($Object -is [System.Collections.IEnumerable] -and -not ($Object -is [string])) {
        $index = 0
        foreach ($item in $Object) {
            $childPath = "$Path[$index]"
            $results += Get-ManifestTodoFields -Object $item -Path $childPath
            $index++
        }
        return $results
    }

    if ($Object -is [PSCustomObject]) {
        foreach ($prop in $Object.PSObject.Properties) {
            $childPath = if ($Path) { "$Path.$($prop.Name)" } else { $prop.Name }
            $results += Get-ManifestTodoFields -Object $prop.Value -Path $childPath
        }
    }

    return $results
}

function Get-SelectedManifestTodoFields {
    param(
        [Parameter(Mandatory = $true)]
        $Manifest,

        [Parameter(Mandatory = $true)]
        [string[]]$SelectedIds,

        [Parameter(Mandatory = $false)]
        [switch]$SkipSourceUri
    )

    $results = @()

    if (-not $SkipSourceUri) {
        $results += Get-ManifestTodoFields -Object $Manifest.sourceUri -Path 'sourceUri'
    }

    $index = 0
    foreach ($component in $Manifest.components) {
        if ($SelectedIds -contains $component.id) {
            $results += Get-ManifestTodoFields -Object $component -Path "components[$index]"
        }
        $index++
    }

    return @($results | Sort-Object -Unique)
}

function Test-HasProperty {
    param(
        $Object,
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    if ($null -eq $Object) {
        return $false
    }

    return ($Object.PSObject.Properties.Name -contains $Name)
}

function Get-ObjectProperty {
    param(
        $Object,
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    if (-not (Test-HasProperty -Object $Object -Name $Name)) {
        return $null
    }

    return $Object.$Name
}

function ConvertTo-HashtableRecursive {
    param([Parameter(Mandatory = $true)]$InputObject)

    if ($null -eq $InputObject) {
        return $null
    }

    if ($InputObject -is [System.Collections.IDictionary]) {
        $table = @{}
        foreach ($key in $InputObject.Keys) {
            $table[$key] = ConvertTo-HashtableRecursive -InputObject $InputObject[$key]
        }
        return $table
    }

    if ($InputObject -is [System.Collections.IEnumerable] -and -not ($InputObject -is [string])) {
        $list = @()
        foreach ($item in $InputObject) {
            $list += ConvertTo-HashtableRecursive -InputObject $item
        }
        return $list
    }

    if ($InputObject -is [PSCustomObject]) {
        $table = @{}
        foreach ($prop in $InputObject.PSObject.Properties) {
            $table[$prop.Name] = ConvertTo-HashtableRecursive -InputObject $prop.Value
        }
        return $table
    }

    return $InputObject
}

function Get-StateFilePath {
    return Join-Path $script:SetupDataDir $script:StateFileName
}

function Get-SetupState {
    $statePath = Get-StateFilePath
    if (-not (Test-Path -LiteralPath $statePath)) {
        return @{
            packageVersion = $null
            components     = @()
        }
    }

    $raw = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
    return ConvertTo-HashtableRecursive -InputObject $raw
}

function Save-SetupState {
    param([Parameter(Mandatory = $true)]$State)

    $stateDir = Split-Path -Parent (Get-StateFilePath)
    if (-not (Test-Path -LiteralPath $stateDir)) {
        New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
    }

    $json = $State | ConvertTo-Json -Depth 10
    Set-Content -LiteralPath (Get-StateFilePath) -Value $json -Encoding UTF8
}

function Update-ComponentState {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ComponentId,

        [Parameter(Mandatory = $true)]
        [string]$PackageVersion,

        [Parameter(Mandatory = $true)]
        [bool]$InstalledByTool,

        [Parameter(Mandatory = $false)]
        $UninstallInfo
    )

    $state = Get-SetupState
    if (-not $state.components) {
        $state.components = @()
    }

    $filtered = @($state.components | Where-Object { $_.id -ne $ComponentId })
    $entry = @{
        id               = $ComponentId
        packageVersion   = $PackageVersion
        timestamp        = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss')
        installedByTool  = $InstalledByTool
        uninstall        = $UninstallInfo
    }

    $filtered += $entry
    $state.components = $filtered
    $state.packageVersion = $PackageVersion
    Save-SetupState -State $state
}

function Remove-ComponentFromState {
    param([Parameter(Mandatory = $true)][string]$ComponentId)

    $state = Get-SetupState
    if (-not $state.components) {
        return
    }

    $state.components = @($state.components | Where-Object { $_.id -ne $ComponentId })
    Save-SetupState -State $state
}

#endregion

#region Inventario

function Get-EnvironmentInventory {
    Write-SetupLog -Level 'INFO' -Component 'INVENTORY' -Message 'Coletando inventario de ambiente...'

    $inventory = @{}

    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem
        $inventory.OSCaption = $os.Caption
        $inventory.OSVersion = $os.Version
        $inventory.OSBuild = $os.BuildNumber
        $inventory.OSArchitecture = $os.OSArchitecture
    }
    catch {
        $inventory.OSCaption = 'desconhecido'
        Write-SetupLog -Level 'WARN' -Component 'INVENTORY' -Message "Falha ao ler Win32_OperatingSystem: $($_.Exception.Message)"
    }

    $inventory.EnvironmentOSVersion = [Environment]::OSVersion.ToString()
    $inventory.ProcessorArchitecture = $env:PROCESSOR_ARCHITECTURE
    $inventory.PowerShellVersion = $PSVersionTable.PSVersion.ToString()

    try {
        $inventory.SecureBootEnabled = Confirm-SecureBootUEFI
    }
    catch {
        $inventory.SecureBootEnabled = $null
        $inventory.SecureBootNote = 'Indisponivel (BIOS legado ou permissao insuficiente)'
    }

    try {
        $hvciPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity'
        $hvci = Get-ItemProperty -Path $hvciPath -ErrorAction SilentlyContinue
        if ($null -ne $hvci -and $null -ne $hvci.Enabled) {
            $inventory.HVCIEnabled = [bool]$hvci.Enabled
        }
        else {
            $inventory.HVCIEnabled = $false
        }
    }
    catch {
        $inventory.HVCIEnabled = $null
        Write-SetupLog -Level 'WARN' -Component 'INVENTORY' -Message "Falha ao ler HVCI: $($_.Exception.Message)"
    }

    try {
        $bcdOutput = & bcdedit /enum '{current}' 2>&1 | Out-String
        $inventory.TestSigning = ($bcdOutput -match 'testsigning\s+Yes')
    }
    catch {
        $inventory.TestSigning = $null
    }

    try {
        $avProducts = Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue
        $inventory.AntiVirusProducts = @($avProducts | ForEach-Object {
            @{
                displayName  = $_.displayName
                productState = $_.productState
            }
        })
    }
    catch {
        $inventory.AntiVirusProducts = @()
        Write-SetupLog -Level 'WARN' -Component 'INVENTORY' -Message "Falha ao enumerar antivirus: $($_.Exception.Message)"
    }

    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem
        $inventory.PartOfDomain = [bool]$cs.PartOfDomain
        $inventory.Domain = $cs.Domain
    }
    catch {
        $inventory.PartOfDomain = $null
    }

    try {
        $drive = Get-PSDrive -Name C -ErrorAction Stop
        $inventory.FreeDiskBytes = [long]$drive.Free
    }
    catch {
        $inventory.FreeDiskBytes = 0
    }

    try {
        $problemDevices = Get-PnpDevice -ErrorAction SilentlyContinue |
            Where-Object { $_.Status -ne 'OK' } |
            Select-Object -Property FriendlyName, InstanceId, Status, Problem, Class
        $inventory.ProblemDevices = @($problemDevices)
    }
    catch {
        $inventory.ProblemDevices = @()
    }

    foreach ($key in ($inventory.Keys | Sort-Object)) {
        $value = $inventory[$key]
        if ($value -is [System.Collections.IEnumerable] -and -not ($value -is [string])) {
            Write-SetupLog -Level 'INFO' -Component 'INVENTORY' -Message "${key}: $(($value | ConvertTo-Json -Compress -Depth 5))"
        }
        else {
            Write-SetupLog -Level 'INFO' -Component 'INVENTORY' -Message "${key}: $value"
        }
    }

    return $inventory
}

function Test-EnvironmentPreconditions {
    param(
        [Parameter(Mandatory = $true)]
        $Manifest
    )

    if (-not (Test-PowerShellVersion)) {
        Exit-Setup -ExitCode 13 `
            -Stage 'pre-condicao' `
            -Cause 'PowerShell inferior a 5.1' `
            -Action 'Execute em PowerShell 5.1 ou superior (Desktop).'
    }

    if ($script:EnvironmentInventory.FreeDiskBytes -lt $Manifest.minFreeDiskBytes) {
        $requiredGb = [math]::Round($Manifest.minFreeDiskBytes / 1GB, 2)
        $freeGb = [math]::Round($script:EnvironmentInventory.FreeDiskBytes / 1GB, 2)
        Exit-Setup -ExitCode 14 `
            -Stage 'pre-condicao' `
            -Cause "Espaco livre insuficiente ($freeGb GB livre, $requiredGb GB exigidos)" `
            -Action 'Libere espaco no disco C: antes de continuar.'
    }
}

#endregion

#region Manifesto

function Get-ManifestContent {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $false)]
        [string]$RemoteUri
    )

    if (Test-Path -LiteralPath $Path) {
        Write-SetupLog -Level 'INFO' -Component 'MANIFEST' -Message "Carregando manifesto local: $Path"
        $json = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
        return ($json | ConvertFrom-Json)
    }

    if (-not $RemoteUri) {
        Exit-Setup -ExitCode 12 `
            -Stage 'manifesto' `
            -Cause "Manifesto nao encontrado em $Path e SourceUri nao informado" `
            -Action 'Informe -ManifestPath ou -SourceUri apontando para manifest.json.'
    }

    $manifestUri = $RemoteUri.TrimEnd('/') + '/manifest.json'
    Write-SetupLog -Level 'INFO' -Component 'MANIFEST' -Message "Baixando manifesto de origem remota"

    try {
        $tempManifest = Join-Path $env:TEMP "pcmflash-manifest-$(Get-Date -Format 'yyyyMMddHHmmss').json"
        Invoke-WebRequest -Uri $manifestUri -OutFile $tempManifest -UseBasicParsing
        $json = Get-Content -LiteralPath $tempManifest -Raw -Encoding UTF8
        return ($json | ConvertFrom-Json)
    }
    catch {
        Exit-Setup -ExitCode 12 `
            -Stage 'manifesto' `
            -Cause "Falha ao baixar manifesto: $($_.Exception.Message)" `
            -Action 'Verifique conectividade e URI de origem.'
    }
}

function Test-ManifestStructure {
    param([Parameter(Mandatory = $true)]$Manifest)

    if ($null -eq $Manifest.schemaVersion) {
        Exit-Setup -ExitCode 12 -Stage 'manifesto' -Cause 'Campo schemaVersion ausente' -Action 'Corrija manifest.json.'
    }

    if ($null -eq $Manifest.components -or $Manifest.components.Count -eq 0) {
        Exit-Setup -ExitCode 12 -Stage 'manifesto' -Cause 'Lista components vazia ou ausente' -Action 'Corrija manifest.json.'
    }

    foreach ($component in $Manifest.components) {
        if (-not $component.id) {
            Exit-Setup -ExitCode 12 -Stage 'manifesto' -Cause 'Componente sem id' -Action 'Corrija manifest.json.'
        }
        if ($null -eq $component.order) {
            Exit-Setup -ExitCode 12 -Stage 'manifesto' -Cause "Componente $($component.id) sem order" -Action 'Corrija manifest.json.'
        }
    }
}

function Get-SetupKitRoot {
    $candidates = @()

    try {
        $arg0 = [Environment]::GetCommandLineArgs()[0]
        if ($arg0) {
            $arg0 = $arg0.Trim('"')
            if ($arg0 -notmatch '(?i)powershell(\.exe)?$') {
                if (-not [IO.Path]::IsPathRooted($arg0)) {
                    $arg0 = [IO.Path]::GetFullPath((Join-Path (Get-Location).Path $arg0))
                }
                if (Test-Path -LiteralPath $arg0) {
                    $candidates += Split-Path -Parent $arg0
                }
            }
        }
    }
    catch {
    }

    try {
        $asm = [Reflection.Assembly]::GetEntryAssembly()
        if ($asm -and $asm.Location) {
            $candidates += Split-Path -Parent $asm.Location
        }
    }
    catch {
    }

    if ($PSScriptRoot) {
        $candidates += $PSScriptRoot
    }

    if ($PSCommandPath) {
        $candidates += (Split-Path -Parent $PSCommandPath)
    }

    $cmd = $MyInvocation.MyCommand
    if ($cmd) {
        $cmdPath = Get-ObjectProperty -Object $cmd -Name 'Path'
        if ($cmdPath) {
            $candidates += (Split-Path -Parent $cmdPath)
        }
        $cmdDef = Get-ObjectProperty -Object $cmd -Name 'Definition'
        if ($cmdDef -and ($cmdDef -like '*.exe' -or $cmdDef -like '*.ps1')) {
            try {
                $candidates += Split-Path -Parent $cmdDef
            }
            catch {
            }
        }
    }

    try {
        $main = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        if ($main) {
            $procName = [IO.Path]::GetFileNameWithoutExtension($main)
            if ($procName -notmatch '(?i)^powershell') {
                $candidates += Split-Path -Parent $main
            }
        }
    }
    catch {
    }

    $candidates += 'C:\pcmflash-kit'
    $candidates += (Get-Location).Path

    $seen = @{}
    $unique = @()
    foreach ($dir in $candidates) {
        if (-not $dir) { continue }
        $key = $dir.ToLowerInvariant()
        if ($seen.ContainsKey($key)) { continue }
        $seen[$key] = $true
        $unique += $dir
    }

    foreach ($dir in $unique) {
        $hasManifest = Test-Path -LiteralPath (Join-Path $dir 'manifest.json')
        $hasPackages = Test-Path -LiteralPath (Join-Path $dir 'packages')
        if ($hasManifest -and $hasPackages) {
            return $dir
        }
    }

    foreach ($dir in $unique) {
        if (Test-Path -LiteralPath (Join-Path $dir 'manifest.json')) {
            return $dir
        }
    }

    foreach ($dir in $unique) {
        if (Test-Path -LiteralPath $dir) {
            return $dir
        }
    }

    return (Get-Location).Path
}

function Set-PcmflashRunAsAdministrator {
    $exeCandidates = @(
        'C:\Program Files (x86)\PCMflash\PCMflash.exe',
        'C:\Program Files\PCMflash\PCMflash.exe'
    )
    $exePaths = @($exeCandidates | Where-Object { Test-Path -LiteralPath $_ })
    if ($exePaths.Count -eq 0) {
        Write-SetupLog -Level 'WARN' -Component 'pcmflash' -Message 'PCMflash.exe ausente; nao foi possivel marcar executar como administrador.'
        return
    }

    $views = @(
        [Microsoft.Win32.RegistryView]::Registry64,
        [Microsoft.Win32.RegistryView]::Registry32
    )
    $subKey = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
    $ok = 0
    foreach ($exePath in $exePaths) {
        foreach ($view in $views) {
            try {
                $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $view)
                $key = $base.CreateSubKey($subKey)
                $key.SetValue($exePath, '~ RUNASADMIN', [Microsoft.Win32.RegistryValueKind]::String)
                $key.Dispose()
                $base.Dispose()
                $ok++
            }
            catch {
                Write-SetupLog -Level 'WARN' -Component 'pcmflash' -Message "Falha ao marcar RUNASADMIN ($view): $($_.Exception.Message)"
            }
        }
    }

    if ($ok -gt 0) {
        Write-SetupLog -Level 'INFO' -Component 'pcmflash' -Message 'PCMflash.exe marcado para abrir somente como administrador.'
    }
}

function Install-OficinaPublisherTrust {
    if (-not $script:KitRoot) { return }

    $cerCandidates = @(
        (Join-Path $script:KitRoot 'oficina-binaria-codesign.cer'),
        (Join-Path $script:KitRoot 'certs\oficina-binaria-codesign.cer')
    )
    $cerPath = $cerCandidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
    if (-not $cerPath) { return }

    try {
        $incoming = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2 $cerPath
        foreach ($storePath in @('Cert:\LocalMachine\TrustedPublisher', 'Cert:\LocalMachine\Root')) {
            $exists = @(Get-ChildItem -Path $storePath -ErrorAction SilentlyContinue | Where-Object {
                $_.Thumbprint -eq $incoming.Thumbprint
            })
            if ($exists.Count -gt 0) { continue }
            Import-Certificate -FilePath $cerPath -CertStoreLocation $storePath | Out-Null
            Write-SetupLog -Level 'INFO' -Component 'SETUP' -Message "Certificado oficina importado em $storePath"
        }
    }
    catch {
        Write-SetupLog -Level 'WARN' -Component 'SETUP' -Message "Falha ao importar certificado oficina: $($_.Exception.Message)"
    }
}

function Unblock-KitFiles {
    if (-not $script:KitRoot -or -not (Test-Path -LiteralPath $script:KitRoot)) {
        return
    }

    Get-ChildItem -LiteralPath $script:KitRoot -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
        Unblock-File -LiteralPath $_.FullName -ErrorAction SilentlyContinue
    }
}

function Get-ResolvedSourceUri {
    param(
        [Parameter(Mandatory = $true)]
        $Manifest
    )

    if ($SourceUri) {
        return $SourceUri.TrimEnd('/')
    }

    $sourceUri = Get-ObjectProperty -Object $Manifest -Name 'sourceUri'
    if ($sourceUri) {
        return $sourceUri.TrimEnd('/')
    }

    return $null
}

function Get-SelectedComponents {
    param(
        [Parameter(Mandatory = $true)]
        $Manifest,

        [Parameter(Mandatory = $true)]
        [string]$InterfaceChoice
    )

    $selected = @($Manifest.components | Where-Object {
        $_.requiredFor -contains $InterfaceChoice
    } | Sort-Object { [int]$_.order }, { $_.id })

    Write-SetupLog -Level 'INFO' -Component 'MANIFEST' -Message "Componentes selecionados para interface '$InterfaceChoice': $(($selected.id -join ', '))"
    return $selected
}

function Write-DryRunReport {
    param(
        [Parameter(Mandatory = $true)]
        $Manifest,

        [Parameter(Mandatory = $true)]
        $SelectedComponents,

        [Parameter(Mandatory = $false)]
        [AllowEmptyCollection()]
        [string[]]$TodoFields = @()
    )

    Write-SetupLog -Level 'INFO' -Component 'DRYRUN' -Message '=== RELATORIO DRY-RUN ==='
    Write-SetupLog -Level 'INFO' -Component 'DRYRUN' -Message "Interface: $Interface"
    Write-SetupLog -Level 'INFO' -Component 'DRYRUN' -Message "Versao do pacote: $($Manifest.packageVersion)"
    Write-SetupLog -Level 'INFO' -Component 'DRYRUN' -Message "Schema: $($Manifest.schemaVersion)"

    $source = Get-ResolvedSourceUri -Manifest $Manifest
    if ($source -and (Test-HasTodoValue -Object $source)) {
        Write-SetupLog -Level 'WARN' -Component 'DRYRUN' -Message 'SourceUri contem placeholder TODO'
    }
    else {
        Write-SetupLog -Level 'INFO' -Component 'DRYRUN' -Message "SourceUri resolvido: $source"
    }

    Write-SetupLog -Level 'INFO' -Component 'DRYRUN' -Message 'Componentes que seriam instalados (em ordem):'
    foreach ($comp in $SelectedComponents) {
        Write-SetupLog -Level 'INFO' -Component 'DRYRUN' -Message "  [$($comp.order)] $($comp.id) - $($comp.displayName)"
    }

    if ($TodoFields.Count -gt 0) {
        Write-SetupLog -Level 'WARN' -Component 'DRYRUN' -Message "Campos TODO pendentes ($($TodoFields.Count)):"
        foreach ($field in ($TodoFields | Sort-Object -Unique)) {
            Write-SetupLog -Level 'WARN' -Component 'DRYRUN' -Message "  - $field"
        }
    }
    else {
        Write-SetupLog -Level 'INFO' -Component 'DRYRUN' -Message 'Nenhum campo TODO encontrado no manifesto.'
    }

    if ($script:EnvironmentInventory.SecureBootEnabled -eq $true) {
        Write-SetupLog -Level 'WARN' -Component 'DRYRUN' -Message 'Secure Boot ativo -  drivers nao assinados podem falhar (Code 52).'
    }

    if ($script:EnvironmentInventory.HVCIEnabled -eq $true) {
        Write-SetupLog -Level 'WARN' -Component 'DRYRUN' -Message 'Integridade de memoria (HVCI) ativa -  drivers nao assinados podem falhar.'
    }

    if ($script:EnvironmentInventory.PartOfDomain -eq $true) {
        Write-SetupLog -Level 'WARN' -Component 'DRYRUN' -Message "Maquina em dominio ($($script:EnvironmentInventory.Domain)) -  politicas podem bloquear drivers."
    }

    foreach ($comp in $SelectedComponents) {
        $detect = Get-ObjectProperty -Object $comp -Name 'detect'
        if (Test-HasTodoValue -Object $detect) {
            Write-SetupLog -Level 'WARN' -Component $comp.id -Message 'Predicados detect nao configurados -  deteccao de instalacao preexistente indisponivel.'
        }
        else {
            $detectResult = Test-ComponentDetect -Component $comp
            Write-SetupLog -Level 'INFO' -Component $comp.id -Message "detect pre-execucao: $(if ($detectResult) { 'INSTALADO' } else { 'AUSENTE' })"
        }
    }

    Write-SetupLog -Level 'INFO' -Component 'DRYRUN' -Message '=== FIM DO RELATORIO DRY-RUN (nenhuma alteracao realizada) ==='
}

#endregion

#region Motor de predicados

function Test-Predicate {
    param(
        [Parameter(Mandatory = $true)]
        $Predicate
    )

    if ($null -eq $Predicate -or $null -eq $Predicate.type) {
        return $false
    }

    if (Test-HasTodoValue -Object $Predicate) {
        return $false
    }

    switch ($Predicate.type) {
        'registry' {
            $regPath = $Predicate.path
            if (-not $regPath) { return $false }

            if (-not (Test-Path -LiteralPath $regPath)) {
                return $false
            }

            $regName = Get-ObjectProperty -Object $Predicate -Name 'name'
            if ($regName) {
                $value = Get-ItemProperty -LiteralPath $regPath -Name $regName -ErrorAction SilentlyContinue
                if ($null -eq $value) { return $false }

                $expectedValue = Get-ObjectProperty -Object $Predicate -Name 'expectedValue'
                if ($expectedValue) {
                    $actual = $value.$regName
                    return ("$actual" -eq "$expectedValue")
                }
            }

            return $true
        }

        'file' {
            $filePath = $Predicate.path
            if (-not $filePath) { return $false }

            $resolvedPath = $null
            if (Test-Path -LiteralPath $filePath) {
                $resolvedPath = $filePath
            }
            else {
                $leaf = Split-Path -Leaf $filePath
                $storeHit = Get-ChildItem -LiteralPath 'C:\Windows\System32\DriverStore\FileRepository' `
                    -Filter $leaf -Recurse -ErrorAction SilentlyContinue |
                    Select-Object -First 1
                if ($storeHit) {
                    $resolvedPath = $storeHit.FullName
                    Write-SetupLog -Level 'INFO' -Component 'PREDICATE' -Message "Arquivo '$leaf' encontrado no DriverStore: $resolvedPath"
                }
            }

            if (-not $resolvedPath) { return $false }

            $minVersion = Get-ObjectProperty -Object $Predicate -Name 'minVersion'
            if ($minVersion) {
                $verInfo = (Get-Item -LiteralPath $resolvedPath).VersionInfo
                if ($null -eq $verInfo -or -not $verInfo.FileVersion) {
                    return $false
                }
                $actual = [version]$verInfo.FileVersion
                $required = [version]$minVersion
                return ($actual -ge $required)
            }

            return $true
        }

        'service' {
            $serviceName = $Predicate.name
            if (-not $serviceName) { return $false }

            $svc = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
            if ($null -eq $svc) { return $false }

            $expectedState = Get-ObjectProperty -Object $Predicate -Name 'state'
            if ($expectedState) {
                return ($svc.Status.ToString() -eq $expectedState)
            }

            return $true
        }

        'driver' {
            $originalName = Get-ObjectProperty -Object $Predicate -Name 'originalName'
            $providerName = Get-ObjectProperty -Object $Predicate -Name 'providerName'

            $filterName = $originalName
            if (-not $filterName) { $filterName = $providerName }
            if (-not $filterName) { return $false }

            try {
                $output = & pnputil /enum-drivers 2>&1 | Out-String
                if ($originalName) {
                    return ($output -match [regex]::Escape($originalName))
                }
                if ($providerName) {
                    return ($output -match [regex]::Escape($providerName))
                }
            }
            catch {
                return $false
            }

            return $false
        }

        'j2534' {
            $vendor = $Predicate.vendor
            if (-not $vendor) { return $false }

            $bases = @(
                'HKLM:\SOFTWARE\WOW6432Node\PassThruSupport.04.04',
                'HKLM:\SOFTWARE\PassThruSupport.04.04'
            )

            foreach ($baseKey in $bases) {
                $vendorKey = Join-Path $baseKey $vendor
                if (-not (Test-Path -LiteralPath $vendorKey)) {
                    continue
                }

                $props = Get-ItemProperty -LiteralPath $vendorKey -ErrorAction SilentlyContinue
                if ($null -eq $props) { continue }

                $dllPath = $null
                if ($props.PSObject.Properties.Name -contains 'FunctionLibrary') {
                    $dllPath = [string]$props.FunctionLibrary
                }
                if (-not $dllPath) { continue }
                if (Test-Path -LiteralPath $dllPath) {
                    return $true
                }
            }

            return $false
        }

        default {
            Write-SetupLog -Level 'WARN' -Component 'PREDICATE' -Message "Tipo de predicado desconhecido: $($Predicate.type)"
            return $false
        }
    }
}

function Write-PredicateFailureDetail {
    param(
        [Parameter(Mandatory = $true)]
        $Predicate,

        [Parameter(Mandatory = $true)]
        [string]$ComponentId
    )

    $predType = Get-ObjectProperty -Object $Predicate -Name 'type'
    if ($predType -eq 'driver') {
        $needle = Get-ObjectProperty -Object $Predicate -Name 'originalName'
        if (-not $needle) {
            $needle = Get-ObjectProperty -Object $Predicate -Name 'providerName'
        }
        try {
            $output = & pnputil /enum-drivers 2>&1 | Out-String
            $hits = @($output -split "`r?`n" | Where-Object { $_ -match '(?i)grdusb|grdkey|guardant|aktiv|scanmatik|smusb|openport|tactrix' })
            if ($hits.Count -eq 0) {
                Write-SetupLog -Level 'WARN' -Component $ComponentId -Message "pnputil sem linhas grd/scanmatik/tactrix (procurava '$needle')."
            }
            else {
                $hits | Select-Object -First 12 | ForEach-Object {
                    Write-SetupLog -Level 'INFO' -Component $ComponentId -Message "pnputil: $_"
                }
            }
        }
        catch {
            Write-SetupLog -Level 'WARN' -Component $ComponentId -Message "Falha ao listar drivers: $($_.Exception.Message)"
        }
    }
    elseif ($predType -eq 'file') {
        $filePath = Get-ObjectProperty -Object $Predicate -Name 'path'
        Write-SetupLog -Level 'WARN' -Component $ComponentId -Message "Arquivo ausente: $filePath"
        if ($filePath) {
            $parent = Split-Path -Parent $filePath
            Write-SetupLog -Level 'INFO' -Component $ComponentId -Message "Pasta destino existe: $(Test-Path -LiteralPath $parent) ($parent)"
        }
        $uninstallRoots = @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
        )
        foreach ($root in $uninstallRoots) {
            if (-not (Test-Path -LiteralPath $root)) { continue }
            Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue | ForEach-Object {
                $props = Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue
                if (-not $props) { return }
                $name = [string](Get-ObjectProperty -Object $props -Name 'DisplayName')
                if (-not $name -or $name -notmatch '(?i)pcmflash|scanmatik|grd|guardant') { return }
                $version = Get-ObjectProperty -Object $props -Name 'DisplayVersion'
                $location = Get-ObjectProperty -Object $props -Name 'InstallLocation'
                Write-SetupLog -Level 'INFO' -Component $ComponentId -Message "Uninstall: $name | $version | $location"
            }
        }
    }
    elseif ($predType -eq 'j2534') {
        $want = Get-ObjectProperty -Object $Predicate -Name 'vendor'
        Write-SetupLog -Level 'WARN' -Component $ComponentId -Message "J2534 vendor nao encontrado: '$want'"
        $bases = @(
            'HKLM:\SOFTWARE\WOW6432Node\PassThruSupport.04.04',
            'HKLM:\SOFTWARE\PassThruSupport.04.04'
        )
        $found = $false
        foreach ($baseKey in $bases) {
            if (-not (Test-Path -LiteralPath $baseKey)) { continue }
            Get-ChildItem -LiteralPath $baseKey -ErrorAction SilentlyContinue | ForEach-Object {
                $found = $true
                Write-SetupLog -Level 'INFO' -Component $ComponentId -Message "J2534 presente: $($_.PSChildName)"
            }
        }
        if (-not $found) {
            Write-SetupLog -Level 'WARN' -Component $ComponentId -Message 'Nenhuma chave PassThruSupport.04.04 no registro.'
        }
        $dll = 'C:\Program Files (x86)\Scanmatik\smj2534.dll'
        Write-SetupLog -Level 'INFO' -Component $ComponentId -Message "smj2534.dll existe: $(Test-Path -LiteralPath $dll)"
    }
}

function Test-PredicateList {
    param(
        [Parameter(Mandatory = $true)]
        $Predicates,

        [Parameter(Mandatory = $true)]
        [string]$ComponentId,

        [Parameter(Mandatory = $true)]
        [string]$Purpose
    )

    if ($null -eq $Predicates -or $Predicates.Count -eq 0) {
        Write-SetupLog -Level 'WARN' -Component $ComponentId -Message "Lista $Purpose vazia -  considerado falso."
        return $false
    }

    $index = 0
    foreach ($predicate in $Predicates) {
        if (Test-HasTodoValue -Object $predicate) {
            Write-SetupLog -Level 'WARN' -Component $ComponentId -Message "${Purpose}[$index]: predicado TODO -  considerado falso."
            $index++
            continue
        }

        $result = Test-Predicate -Predicate $predicate
        Write-SetupLog -Level 'INFO' -Component $ComponentId -Message "${Purpose}[$index] tipo=$($predicate.type): $(if ($result) { 'OK' } else { 'FALHA' })"

        if (-not $result) {
            Write-PredicateFailureDetail -Predicate $predicate -ComponentId $ComponentId
            return $false
        }

        $index++
    }

    return $true
}

function Test-ComponentDetect {
    param([Parameter(Mandatory = $true)]$Component)
    return (Test-PredicateList -Predicates $Component.detect -ComponentId $Component.id -Purpose 'detect')
}

function Test-ComponentValidate {
    param([Parameter(Mandatory = $true)]$Component)
    return (Test-PredicateList -Predicates $Component.validate -ComponentId $Component.id -Purpose 'validate')
}

function Get-AttributedFailureExitCode {
    param(
        [Parameter(Mandatory = $true)]
        [int]$DefaultExitCode,

        [Parameter(Mandatory = $false)]
        [string]$Stage = ''
    )

    if ($script:EnvironmentInventory.PartOfDomain -eq $true -and
        ($Stage -match 'instalacao|download|integridade')) {
        return 51
    }

    $thirdPartyAv = @($script:EnvironmentInventory.AntiVirusProducts | Where-Object {
        $_.displayName -and ($_.displayName -notmatch '(?i)windows defender|microsoft defender')
    })

    if ($thirdPartyAv.Count -gt 0 -and ($Stage -match 'instalacao|download|integridade')) {
        return 50
    }

    if ($script:AvExclusionFailed -and ($Stage -match 'instalacao|download')) {
        return 50
    }

    return $DefaultExitCode
}

#endregion

#region Download e integridade

function Initialize-DownloadDirectory {
    $dir = Join-Path $env:TEMP "pcmflash-setup-$(Get-Date -Format 'yyyyMMddHHmmss')"
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $script:DownloadDir = $dir
    Write-SetupLog -Level 'INFO' -Component 'DOWNLOAD' -Message "Diretorio temporario: $dir"
    return $dir
}

function Get-FileSha256 {
    param([Parameter(Mandatory = $true)][string]$Path)

    try {
        $hash = Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop
        if (-not $hash -or -not $hash.Hash) {
            throw "Get-FileHash nao retornou Hash para $Path"
        }
        return $hash.Hash.ToLowerInvariant()
    }
    catch {
        $exitCode = Get-AttributedFailureExitCode -DefaultExitCode 50 -Stage 'integridade'
        Exit-Setup -ExitCode $exitCode `
            -Stage 'integridade' `
            -Cause "Nao foi possivel ler o pacote (antivirus pode ter quarentenado): $($_.Exception.Message)" `
            -Action 'Adicione exclusao no Defender para C:\pcmflash-kit e %TEMP%\pcmflash-setup-* e restaure GrdDrivers.exe da quarentena.'
    }
}

function Get-PackagePath {
    param(
        [Parameter(Mandatory = $true)]
        $Component,

        [Parameter(Mandatory = $true)]
        [string]$SourceBase,

        [Parameter(Mandatory = $true)]
        [string]$DownloadDirectory,

        [Parameter(Mandatory = $false)]
        [string]$LocalPackageDir
    )

    $localPath = Join-Path $DownloadDirectory $Component.file

    if (Test-Path -LiteralPath $localPath) {
        Write-SetupLog -Level 'INFO' -Component $Component.id -Message "Pacote ja presente localmente: $localPath"
        return $localPath
    }

    if ($LocalPackageDir -and (Test-Path -LiteralPath $LocalPackageDir)) {
        $packageSource = Join-Path $LocalPackageDir $Component.file
        if (Test-Path -LiteralPath $packageSource) {
            Write-SetupLog -Level 'INFO' -Component $Component.id -Message "Usando pacote em PackageDir (sem copiar para TEMP): $packageSource"
            return $packageSource
        }
    }

    $uri = "$SourceBase/$($Component.file)"
    Write-SetupLog -Level 'INFO' -Component $Component.id -Message "Baixando pacote"

    try {
        $timeoutMs = [int]$script:Manifest.downloadTimeoutSeconds * 1000
        $webClient = New-Object System.Net.WebClient
        $webClient.DownloadFile($uri, $localPath)
        $webClient.Dispose()
    }
    catch {
        $exitCode = Get-AttributedFailureExitCode -DefaultExitCode 20 -Stage 'download'
        $cause = $_.Exception.Message
        if ($exitCode -eq 51) {
            $cause += '; politica de dominio pode bloquear download'
        }
        elseif ($exitCode -eq 50) {
            $cause += '; antivirus pode bloquear download'
        }
        Exit-Setup -ExitCode $exitCode `
            -Component $Component.id `
            -Stage 'download' `
            -Cause $cause `
            -Action 'Verifique conectividade, URI de origem e permissoes de escrita.'
    }

    return $localPath
}

function Test-PackageIntegrity {
    param(
        [Parameter(Mandatory = $true)]
        $Component,

        [Parameter(Mandatory = $true)]
        [string]$PackagePath
    )

    if (Test-HasTodoValue -Object $Component.sha256) {
        Write-SetupLog -Level 'WARN' -Component $Component.id -Message 'SHA-256 nao configurado (TODO) -  verificacao ignorada.'
        return
    }

    $expected = $Component.sha256.ToLowerInvariant()
    $actual = Get-FileSha256 -Path $PackagePath

    Write-SetupLog -Level 'INFO' -Component $Component.id -Message "SHA-256 calculado: $actual"

    if ($actual -ne $expected) {
        Exit-Setup -ExitCode 21 `
            -Component $Component.id `
            -Stage 'integridade' `
            -Cause 'Hash SHA-256 divergente do manifesto' `
            -Action 'Baixe novamente o pacote ou atualize sha256 no manifesto.'
    }
}

#endregion

#region Antivirus

    function Add-AntivirusExclusions {
    param(
        [Parameter(Mandatory = $false)]
        [AllowEmptyCollection()]
        [string[]]$Paths = @(),

        [Parameter(Mandatory = $false)]
        [AllowEmptyCollection()]
        [string[]]$Processes = @()
    )

    if ($SkipAvExclusion) {
        Write-SetupLog -Level 'INFO' -Component 'AV' -Message 'Exclusoes de antivirus ignoradas (-SkipAvExclusion).'
        return
    }

    $thirdParty = @($script:EnvironmentInventory.AntiVirusProducts | Where-Object {
        $_.displayName -and ($_.displayName -notmatch '(?i)windows defender|microsoft defender')
    })

    foreach ($av in $thirdParty) {
        Write-SetupLog -Level 'WARN' -Component 'AV' -Message "Antivirus de terceiros detectado: $($av.displayName). Configure exclusao manual para os diretorios de instalacao e download."
    }

    foreach ($path in $Paths) {
        if (-not $path) { continue }

        try {
            Add-MpPreference -ExclusionPath $path -ErrorAction Stop
            Write-SetupLog -Level 'INFO' -Component 'AV' -Message "Exclusao Defender adicionada: $path"
        }
        catch {
            $script:AvExclusionFailed = $true
            Write-SetupLog -Level 'WARN' -Component 'AV' -Message "Falha ao adicionar exclusao Defender para $path : $($_.Exception.Message)"
        }
    }

    foreach ($processName in $Processes) {
        if (-not $processName) { continue }

        try {
            Add-MpPreference -ExclusionProcess $processName -ErrorAction Stop
            Write-SetupLog -Level 'INFO' -Component 'AV' -Message "Exclusao Defender de processo: $processName"
        }
        catch {
            $script:AvExclusionFailed = $true
            Write-SetupLog -Level 'WARN' -Component 'AV' -Message "Falha ao excluir processo Defender $processName : $($_.Exception.Message)"
        }
    }
}

#endregion

#region Instalacao

function Invoke-DriverInstall {
    param(
        [Parameter(Mandatory = $true)]
        $Component,

        [Parameter(Mandatory = $true)]
        [string]$InfPath,

        [Parameter(Mandatory = $true)]
        [int]$TimeoutSeconds
    )

    $logOut = Join-Path $script:DownloadDir "$($Component.id)-pnputil-stdout.log"
    $logErr = Join-Path $script:DownloadDir "$($Component.id)-pnputil-stderr.log"

    Write-SetupLog -Level 'INFO' -Component $Component.id -Message "Executando pnputil /add-driver $InfPath /install /subdirs"

    $proc = Start-Process -FilePath 'pnputil.exe' `
        -ArgumentList @('/add-driver', $InfPath, '/install', '/subdirs') `
        -Wait -PassThru `
        -RedirectStandardOutput $logOut `
        -RedirectStandardError $logErr `
        -NoNewWindow

    if (Test-Path -LiteralPath $logOut) {
        Get-Content -LiteralPath $logOut | ForEach-Object {
            Write-SetupLog -Level 'INFO' -Component $Component.id -Message "pnputil: $_"
        }
    }

    return $proc.ExitCode
}

function Get-ValidateFailureAction {
    param([Parameter(Mandatory = $true)][string]$ComponentId)

    switch ($ComponentId) {
        'grd' {
            return 'O GrdDrivers /quiet pode sair 0 sem publicar o .inf. Instale o GrdDrivers.exe pela janela (sem /quiet).'
        }
        'scanmatik' {
            return 'O Inno /VERYSILENT pode sair 0 sem gravar J2534. Instale o Scanmatik pela janela e confira PassThruSupport.04.04.'
        }
        'pcmflash' {
            return 'O Inno /VERYSILENT pode sair 0 sem criar PCMflash.exe. Instale o pcmflash-1.2.0.exe pela janela e rode o installer de novo.'
        }
        default {
            return 'Instale o componente pela janela (nao silencioso) e execute o installer de novo.'
        }
    }
}

function Wait-RelatedInstallerProcesses {
    param(
        [Parameter(Mandatory = $true)][string]$PackagePath,
        [Parameter(Mandatory = $true)][int]$TimeoutSeconds
    )

    $exeName = [System.IO.Path]::GetFileName($PackagePath)
    if (-not $exeName) { return }

    $cacheName = '._cache_' + $exeName
    $deadline = (Get-Date).AddSeconds([Math]::Max(1, $TimeoutSeconds))
    $sawChild = $false

    do {
        $matches = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
            $_.CommandLine -and (
                $_.CommandLine -like "*$exeName*" -or
                $_.CommandLine -like "*$cacheName*" -or
                $_.CommandLine -like '* /SL5=*'
            )
        })
        if ($matches.Count -eq 0) {
            break
        }
        $sawChild = $true
        Start-Sleep -Seconds 1
    } while ((Get-Date) -lt $deadline)

    if ($sawChild) {
        Write-SetupLog -Level 'INFO' -Component 'SETUP' -Message "Aguardou processo relacionado a $exeName / $cacheName encerrar."
    }
}

function Write-InnoRemnantDetail {
    param(
        [Parameter(Mandatory = $true)][string]$ComponentId,
        [Parameter(Mandatory = $false)][string]$Needle
    )

    if (-not $Needle) { return }

    $roots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
    )
    $found = $false
    foreach ($root in $roots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue | ForEach-Object {
            $props = Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue
            if (-not $props) { return }
            $name = [string](Get-ObjectProperty -Object $props -Name 'DisplayName')
            if (-not $name -or $name -notmatch [regex]::Escape($Needle)) { return }
            $found = $true
            $version = Get-ObjectProperty -Object $props -Name 'DisplayVersion'
            $location = Get-ObjectProperty -Object $props -Name 'InstallLocation'
            $unins = Get-ObjectProperty -Object $props -Name 'UninstallString'
            Write-SetupLog -Level 'WARN' -Component $ComponentId -Message "Inno residual: $name | $version | $location | $unins"
        }
    }
    if (-not $found) {
        Write-SetupLog -Level 'INFO' -Component $ComponentId -Message "Nenhuma chave Uninstall residual com '$Needle'."
    }
}

function Get-QuotedExeFromCommand {
    param([Parameter(Mandatory = $false)][string]$Raw)

    if (-not $Raw) { return $null }
    if ($Raw -match '"([^"]+\.exe)"') { return $Matches[1] }
    if ($Raw -match '(?i)(^|[ ])([a-z]:\\[^\s]*\.exe)') { return $Matches[2] }
    return $null
}

function Invoke-MismatchedInnoCleanup {
    param(
        [Parameter(Mandatory = $true)]$Component,
        [Parameter(Mandatory = $true)][int]$TimeoutSeconds
    )

    $installPath = Get-ObjectProperty -Object $Component -Name 'installPath'
    if (-not $installPath -or (Test-HasTodoValue -Object $installPath)) {
        return
    }

    $want = $installPath.TrimEnd('\')
    $needle = [regex]::Escape($Component.id)
    $roots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
    )

    foreach ($root in $roots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        foreach ($key in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            $props = Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction SilentlyContinue
            if (-not $props) { continue }

            $name = [string](Get-ObjectProperty -Object $props -Name 'DisplayName')
            if (-not $name -or $name -notmatch $needle) { continue }

            $quiet = [string](Get-ObjectProperty -Object $props -Name 'QuietUninstallString')
            $plain = [string](Get-ObjectProperty -Object $props -Name 'UninstallString')
            $raw = if ($quiet) { $quiet } else { $plain }
            $exe = Get-QuotedExeFromCommand -Raw $raw
            if (-not $exe -or $exe -notmatch '(?i)unins000\.exe$') { continue }
            if (-not (Test-Path -LiteralPath $exe)) { continue }

            $location = [string](Get-ObjectProperty -Object $props -Name 'InstallLocation')
            if (-not $location) { continue }
            $have = $location.TrimEnd('\')
            if ($have -ieq $want) { continue }

            Write-SetupLog -Level 'WARN' -Component $Component.id -Message "Inno residual em pasta diferente ('$have' != '$want'). Desinstalando $exe antes de reinstalar."

            $uninsArgs = '/SILENT'
            if ($raw -match '(?i)/VERYSILENT') {
                $uninsArgs = '/VERYSILENT'
            }

            $workDir = Split-Path -Parent $exe
            $proc = Start-InstallerProcess -FilePath $exe -WorkingDirectory $workDir -ArgumentLine $uninsArgs
            if ($null -eq $proc) {
                Write-SetupLog -Level 'WARN' -Component $Component.id -Message 'Falha ao iniciar unins residual.'
                continue
            }

            $finished = $proc.WaitForExit([Math]::Max(1000, $TimeoutSeconds * 1000))
            if (-not $finished) {
                Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
                Write-SetupLog -Level 'WARN' -Component $Component.id -Message 'Timeout no unins residual.'
                continue
            }

            Wait-RelatedInstallerProcesses -PackagePath $exe -TimeoutSeconds 60
            Write-SetupLog -Level 'INFO' -Component $Component.id -Message "Unins residual exit: $($proc.ExitCode)"
        }
    }
}

function Write-InnoLogTail {
    param(
        [Parameter(Mandatory = $true)][string]$ComponentId,
        [Parameter(Mandatory = $true)][string]$LogPath
    )

    if (-not (Test-Path -LiteralPath $LogPath)) {
        Write-SetupLog -Level 'WARN' -Component $ComponentId -Message "Log do vendor nao gerado: $LogPath"
        return
    }

    Write-SetupLog -Level 'INFO' -Component $ComponentId -Message "Log do vendor: $LogPath"
    Get-Content -LiteralPath $LogPath -Tail 40 -ErrorAction SilentlyContinue | ForEach-Object {
        Write-SetupLog -Level 'INFO' -Component $ComponentId -Message "vendor: $_"
    }
}

function Get-DosShortPath {
    param([Parameter(Mandatory = $true)][string]$Path)

    $parent = Split-Path -Parent $Path
    $leaf = Split-Path -Leaf $Path
    if (-not $parent -or -not (Test-Path -LiteralPath $parent)) {
        return $Path
    }

    try {
        $fso = New-Object -ComObject Scripting.FileSystemObject
        $shortParent = $fso.GetFolder($parent).ShortPath
        if ($shortParent) {
            return (Join-Path $shortParent $leaf)
        }
    }
    catch {
        return $Path
    }

    return $Path
}

function Get-InstallerArgumentLine {
    param([Parameter(Mandatory = $false)][string[]]$Arguments)

    if (-not $Arguments -or $Arguments.Count -eq 0) {
        return ''
    }

    $parts = foreach ($arg in $Arguments) {
        if ($null -eq $arg -or $arg -eq '') { continue }
        if ($arg -match '^(/(?:DIR|LOG)=)(.*)$') {
            $prefix = $Matches[1]
            $value = $Matches[2].Trim('"')
            if ($value -match '\s') {
                '{0}"{1}"' -f $prefix, $value
            }
            else {
                $prefix + $value
            }
        }
        else {
            $arg
        }
    }

    return ($parts -join ' ')
}

function Start-InstallerProcess {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [Parameter(Mandatory = $true)][string]$WorkingDirectory,
        [Parameter(Mandatory = $false)][string]$ArgumentLine
    )

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.WorkingDirectory = $WorkingDirectory
    $psi.UseShellExecute = $false
    if ($ArgumentLine) {
        $psi.Arguments = $ArgumentLine
    }

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    $started = $proc.Start()
    if (-not $started) {
        return $null
    }

    return $proc
}

function Invoke-ComponentInstaller {
    param(
        [Parameter(Mandatory = $true)]
        $Component,

        [Parameter(Mandatory = $true)]
        [string]$PackagePath,

        [Parameter(Mandatory = $true)]
        [int]$TimeoutSeconds,

        [Parameter(Mandatory = $false)]
        [string[]]$ArgumentOverride
    )

    $installer = $Component.installer
    $kind = if ($installer.kind) { $installer.kind } else { 'unknown' }
    $driverInf = Get-ObjectProperty -Object $Component -Name 'driverInf'

    if ($kind -eq 'inf' -or ($driverInf -and -not (Test-HasTodoValue -Object $driverInf))) {
        $infPath = if ($driverInf) { $driverInf } else { $PackagePath }
        if (-not [System.IO.Path]::IsPathRooted($infPath)) {
            $infPath = Join-Path (Split-Path -Parent $PackagePath) $infPath
        }
        return (Invoke-DriverInstall -Component $Component -InfPath $infPath -TimeoutSeconds $TimeoutSeconds)
    }

    if ($ArgumentOverride) {
        $silentArgs = @($ArgumentOverride | Where-Object { $_ -and -not (Test-HasTodoValue -Object $_) })
    }
    else {
        $silentArgs = @($installer.silentArgs | Where-Object { $_ -and -not (Test-HasTodoValue -Object $_) })
    }

    $vendorLog = $null
    if ($script:DownloadDir) {
        if ($kind -eq 'inno') {
            $vendorLog = Join-Path $script:DownloadDir "$($Component.id)-inno.log"
            $silentArgs += "/LOG=$vendorLog"
            $installPath = Get-ObjectProperty -Object $Component -Name 'installPath'
            if ($installPath -and -not (Test-HasTodoValue -Object $installPath)) {
                $dirForInno = Get-DosShortPath -Path $installPath
                Write-SetupLog -Level 'INFO' -Component $Component.id -Message "Inno /DIR=$dirForInno (alvo $installPath)"
                $silentArgs += "/DIR=$dirForInno"
            }
            Write-InnoRemnantDetail -ComponentId $Component.id -Needle $Component.id
            Invoke-MismatchedInnoCleanup -Component $Component -TimeoutSeconds $TimeoutSeconds
        }
        elseif ($kind -eq 'burn') {
            $vendorLog = Join-Path $script:DownloadDir "$($Component.id)-burn.log"
            $silentArgs += "/log:$vendorLog"
        }
    }

    $workDir = Split-Path -Parent $PackagePath
    if ($kind -eq 'inno' -and $script:DownloadDir) {
        $workDir = $script:DownloadDir
    }
    $timeoutMs = [Math]::Max(1000, $TimeoutSeconds * 1000)

    $argLine = Get-InstallerArgumentLine -Arguments $silentArgs
    Write-SetupLog -Level 'INFO' -Component $Component.id -Message "Executando instalador: $PackagePath $argLine (timeout ${TimeoutSeconds}s)"

    $proc = Start-InstallerProcess -FilePath $PackagePath -WorkingDirectory $workDir -ArgumentLine $argLine

    if ($null -eq $proc) {
        Write-SetupLog -Level 'ERROR' -Component $Component.id -Message 'Start-Process nao retornou processo.'
        return -1
    }

    $startedAt = Get-Date
    $finished = $proc.WaitForExit($timeoutMs)
    if (-not $finished) {
        Write-SetupLog -Level 'WARN' -Component $Component.id -Message "Timeout de ${TimeoutSeconds}s. Encerrando PID $($proc.Id) ($($proc.ProcessName))."
        try {
            Stop-Process -Id $proc.Id -Force -ErrorAction Stop
        }
        catch {
            Write-SetupLog -Level 'WARN' -Component $Component.id -Message "Falha ao encerrar instalador: $($_.Exception.Message)"
        }
        Get-Process -Name $proc.ProcessName -ErrorAction SilentlyContinue | ForEach-Object {
            if (-not $_.HasExited) {
                Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
            }
        }
        return -2
    }

    $exitCode = $proc.ExitCode
    Write-SetupLog -Level 'INFO' -Component $Component.id -Message "Exit code do instalador: $exitCode"

    if ($kind -eq 'inno' -or $kind -eq 'burn') {
        $elapsedStub = [Math]::Round(((Get-Date) - $startedAt).TotalSeconds, 1)
        if ($elapsedStub -gt 0 -and $elapsedStub -lt 3) {
            Write-SetupLog -Level 'INFO' -Component $Component.id -Message "$kind stub encerrou em ${elapsedStub}s (exit $exitCode). Aguardando processo filho (/SL5 ou ._cache_)."
        }
        Wait-RelatedInstallerProcesses -PackagePath $PackagePath -TimeoutSeconds 60
        if ($vendorLog) {
            Write-InnoLogTail -ComponentId $Component.id -LogPath $vendorLog
        }
    }

    return $exitCode
}

function Test-InstallerExitCode {
    param(
        [Parameter(Mandatory = $true)]
        $Component,

        [Parameter(Mandatory = $true)]
        [int]$ExitCode
    )

    $successCodes = @($Component.installer.successExitCodes)
    $rebootCodes = @($Component.installer.rebootExitCodes)

    if ($rebootCodes -contains $ExitCode) {
        $script:RebootPending = $true
        Write-SetupLog -Level 'WARN' -Component $Component.id -Message "Instalador solicitou reinicio (exit $ExitCode)."
        return $true
    }

    if ($successCodes -contains $ExitCode) {
        return $true
    }

    if ($Component.installer.kind -eq 'unknown') {
        Write-SetupLog -Level 'WARN' -Component $Component.id -Message "Instalador unknown com exit $ExitCode -  validacao dependera dos predicados validate."
        return $true
    }

    return $false
}

function Install-Component {
    param(
        [Parameter(Mandatory = $true)]
        $Component,

        [Parameter(Mandatory = $true)]
        [string]$PackagePath
    )

    $timeout = [int]$script:Manifest.installTimeoutSeconds
    $componentTimeout = Get-ObjectProperty -Object $Component -Name 'installTimeoutSeconds'
    if ($componentTimeout) {
        $timeout = [int]$componentTimeout
    }

    $exitCode = Invoke-ComponentInstaller -Component $Component -PackagePath $PackagePath -TimeoutSeconds $timeout

    if ($exitCode -eq -2) {
        Write-SetupLog -Level 'WARN' -Component $Component.id -Message 'Instalador nao encerrou no tempo limite. Conferindo validate...'
        if (Test-ComponentValidate -Component $Component) {
            Write-SetupLog -Level 'INFO' -Component $Component.id -Message 'Timeout, mas validate OK - tratando como instalado.'
            return
        }

        Exit-Setup -ExitCode 30 `
            -Component $Component.id `
            -Stage 'instalacao' `
            -Cause "Instalador nao encerrou em ${timeout}s e validate falhou" `
            -Action 'Encerre GrdDrivers.exe no Gerenciador de Tarefas, reinicie se pedido e execute de novo.'
    }

    if (-not (Test-InstallerExitCode -Component $Component -ExitCode $exitCode)) {
        $installExit = $script:InstallExitCodes[$Component.id]
        if (-not $installExit) { $installExit = 30 }

        $cause = "Instalador retornou exit code $exitCode"
        $action = 'Consulte o log do instalador e execute novamente com -Force se necessario.'

        if ($script:EnvironmentInventory.PartOfDomain) {
            $cause += '; maquina em dominio pode bloquear instalacao'
        }

        $installExit = Get-AttributedFailureExitCode -DefaultExitCode $installExit -Stage 'instalacao'
        if ($installExit -eq 51) {
            $action = 'Verifique politicas de grupo ou contate administrador de dominio.'
        }
        elseif ($installExit -eq 50) {
            $action = 'Adicione exclusao no antivirus ou execute com ambiente sem bloqueio.'
        }

        Exit-Setup -ExitCode $installExit `
            -Component $Component.id `
            -Stage 'instalacao' `
            -Cause $cause `
            -Action $action
    }
}

#endregion

#region Validacao integrada PnP e J2534

function Test-PnpDeviceValidation {
    param(
        [Parameter(Mandatory = $true)]
        $Component
    )

    $pnpDevices = Get-ObjectProperty -Object $Component -Name 'pnpDevices'
    if (-not $pnpDevices) {
        return $true
    }

    $allOk = $true

    foreach ($pnpSpec in @($pnpDevices)) {
        $hardwareId = Get-ObjectProperty -Object $pnpSpec -Name 'hardwareId'
        if (Test-HasTodoValue -Object $hardwareId) {
            Write-SetupLog -Level 'WARN' -Component $Component.id -Message 'HardwareID TODO -  validacao PnP ignorada.'
            continue
        }

        $optional = [bool](Get-ObjectProperty -Object $pnpSpec -Name 'optional')

        $devices = @(Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object {
            $_.InstanceId -like "*$hardwareId*" -or
            ($_.HardwareID -and ($_.HardwareID -join '|') -like "*$hardwareId*")
        })

        if ($devices.Count -eq 0) {
            if ($optional) {
                Write-SetupLog -Level 'WARN' -Component $Component.id -Message "Dispositivo com HardwareID '$hardwareId' ausente -  interface nao conectada (nao e erro de instalacao)."
            }
            else {
                Write-SetupLog -Level 'ERROR' -Component $Component.id -Message "Dispositivo com HardwareID '$hardwareId' ausente e nao opcional."
                $allOk = $false
            }
            continue
        }

        foreach ($device in $devices) {
            Write-SetupLog -Level 'INFO' -Component $Component.id -Message "PnP: $($device.FriendlyName) Status=$($device.Status) Problem=$($device.Problem)"

            if ($device.Status -eq 'Error') {
                if ($device.Problem -eq 52) {
                    $cause = 'Driver recusado por assinatura (Code 52)'
                    if ($script:EnvironmentInventory.SecureBootEnabled) {
                        $cause += '; Secure Boot ativo'
                    }
                    if ($script:EnvironmentInventory.HVCIEnabled) {
                        $cause += '; HVCI ativo'
                    }
                    Exit-Setup -ExitCode 42 `
                        -Component $Component.id `
                        -Stage 'validacao-pnp' `
                        -Cause $cause `
                        -Action 'Assine o driver ou desative Secure Boot/HVCI conforme procedimento de laboratorio.'
                }

                if ($device.Problem -eq 43) {
                    Exit-Setup -ExitCode 43 `
                        -Component $Component.id `
                        -Stage 'validacao-pnp' `
                        -Cause 'Falha de hardware ou driver (Code 43)' `
                        -Action 'Verifique cabo, interface e reinstale o driver.'
                }

                Write-SetupLog -Level 'ERROR' -Component $Component.id -Message "Dispositivo com erro: Problem=$($device.Problem)"
                $allOk = $false
            }
        }
    }

    return $allOk
}

function Test-IntegratedJ2534Validation {
    param(
        [Parameter(Mandatory = $true)]
        $SelectedComponents
    )

    $interfaceComponents = @($SelectedComponents | Where-Object { $_.id -in @('tactrix', 'scanmatik') })

    foreach ($comp in $interfaceComponents) {
        $j2534Predicates = @($comp.validate | Where-Object { $_.type -eq 'j2534' })

        if ($j2534Predicates.Count -eq 0) {
            continue
        }

        foreach ($pred in $j2534Predicates) {
            if (Test-HasTodoValue -Object $pred.vendor) {
                Write-SetupLog -Level 'WARN' -Component $comp.id -Message 'Vendor J2534 TODO -  validacao integrada ignorada.'
                continue
            }

            if (-not (Test-Predicate -Predicate $pred)) {
                Exit-Setup -ExitCode 44 `
                    -Component $comp.id `
                    -Stage 'validacao-j2534' `
                    -Cause "Registro J2534 ausente ou orfao para vendor '$($pred.vendor)'" `
                    -Action 'Reinstale o driver da interface ou corrija vendor no manifesto.'
            }

            Write-SetupLog -Level 'INFO' -Component $comp.id -Message "J2534 valido para vendor '$($pred.vendor)'."
        }
    }
}

function Test-IntegratedValidation {
    param(
        [Parameter(Mandatory = $true)]
        $SelectedComponents
    )

    Test-IntegratedJ2534Validation -SelectedComponents $SelectedComponents | Out-Null

    foreach ($comp in $SelectedComponents) {
        if ($comp.id -in @('tactrix', 'scanmatik')) {
            Test-PnpDeviceValidation -Component $comp | Out-Null
        }
    }
}

#endregion

#region Rollback

function Get-UninstallNamePattern {
    param([Parameter(Mandatory = $true)][string]$ComponentId)

    switch ($ComponentId) {
        'grd' { return 'guardant' }
        'scanmatik' { return 'scanmatik' }
        'pcmflash' { return 'pcmflash' }
        'tactrix' { return 'tactrix|openport' }
        default { return [regex]::Escape($ComponentId) }
    }
}

function Find-UninstallExeFromRegistry {
    param(
        [Parameter(Mandatory = $true)][string]$ComponentId,
        [Parameter(Mandatory = $false)][string]$ExpectedLeaf
    )

    $namePattern = Get-UninstallNamePattern -ComponentId $ComponentId
    $roots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
    )

    foreach ($root in $roots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        foreach ($key in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            $props = Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction SilentlyContinue
            if (-not $props) { continue }
            $name = [string](Get-ObjectProperty -Object $props -Name 'DisplayName')
            if (-not $name -or $name -notmatch "(?i)$namePattern") { continue }

            foreach ($propName in @('QuietUninstallString', 'UninstallString')) {
                $raw = [string](Get-ObjectProperty -Object $props -Name $propName)
                if (-not $raw) { continue }
                if ($raw -notmatch '"([^"]+\.exe)"') { continue }
                $candidate = $Matches[1]
                if ($ExpectedLeaf -and ([IO.Path]::GetFileName($candidate) -ne $ExpectedLeaf)) { continue }
                if (Test-Path -LiteralPath $candidate) {
                    return $candidate
                }
            }
        }
    }

    return $null
}

function Find-UninstallExeFromPackageCache {
    param([Parameter(Mandatory = $true)][string]$FileName)

    $cacheRoot = 'C:\ProgramData\Package Cache'
    if (-not (Test-Path -LiteralPath $cacheRoot)) {
        return $null
    }

    $hit = Get-ChildItem -LiteralPath $cacheRoot -Filter $FileName -Recurse -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($hit) {
        return $hit.FullName
    }

    return $null
}

function Resolve-UninstallSpec {
    param(
        [Parameter(Mandatory = $true)] $Component,
        $UninstallSpec
    )

    if ($null -eq $UninstallSpec) {
        return $null
    }

    $spec = ConvertTo-HashtableRecursive -InputObject $UninstallSpec
    if ($null -eq $spec) {
        return $null
    }

    $kind = $null
    $exePath = $null
    if ($spec -is [System.Collections.IDictionary]) {
        if ($spec.Contains('kind')) { $kind = $spec['kind'] }
        if ($spec.Contains('path')) { $exePath = $spec['path'] }
    }
    else {
        $kind = Get-ObjectProperty -Object $spec -Name 'kind'
        $exePath = Get-ObjectProperty -Object $spec -Name 'path'
    }

    if ($kind -ne 'exe') {
        return $spec
    }

    if ($exePath -and (Test-Path -LiteralPath $exePath)) {
        return $spec
    }

    $leaf = 'GrdDrivers.exe'
    if ($exePath) {
        $leaf = [IO.Path]::GetFileName($exePath)
    }
    elseif ($Component.id -eq 'grd') {
        $leaf = 'GrdDrivers.exe'
    }

    $resolved = Find-UninstallExeFromRegistry -ComponentId $Component.id -ExpectedLeaf $leaf
    if (-not $resolved -and $leaf) {
        $resolved = Find-UninstallExeFromPackageCache -FileName $leaf
    }

    if ($resolved) {
        Write-SetupLog -Level 'INFO' -Component $Component.id -Message "Uninstall resolvido (GUID/caminho local): $resolved"
        if ($spec -is [System.Collections.IDictionary]) {
            $spec['path'] = $resolved
        }
        else {
            $spec.path = $resolved
        }
        return $spec
    }

    return $spec
}

function Invoke-ComponentUninstall {
    param(
        [Parameter(Mandatory = $true)]
        $Component,

        [Parameter(Mandatory = $true)]
        $UninstallSpec
    )

    if ($null -eq $UninstallSpec -or (Test-HasTodoValue -Object $UninstallSpec)) {
        Write-SetupLog -Level 'WARN' -Component $Component.id -Message 'Metodo de desinstalacao nao configurado -  componente preservado.'
        return $false
    }

    $UninstallSpec = Resolve-UninstallSpec -Component $Component -UninstallSpec $UninstallSpec
    $kind = $null
    if ($UninstallSpec -is [System.Collections.IDictionary] -and $UninstallSpec.Contains('kind')) {
        $kind = $UninstallSpec['kind']
    }
    else {
        $kind = $UninstallSpec.kind
    }

    if ($kind -eq 'msi') {
        $productCode = $UninstallSpec.productCode
        if (-not $productCode) {
            Write-SetupLog -Level 'WARN' -Component $Component.id -Message 'productCode ausente para desinstalacao MSI.'
            return $false
        }

        $args = @('/x', $productCode, '/qn')
        if ($UninstallSpec.args) {
            $args = @($UninstallSpec.args)
        }

        $proc = Start-Process -FilePath 'msiexec.exe' -ArgumentList $args -Wait -PassThru -NoNewWindow
        Write-SetupLog -Level 'INFO' -Component $Component.id -Message "Desinstalacao MSI exit: $($proc.ExitCode)"
        return ($proc.ExitCode -eq 0 -or $proc.ExitCode -eq 3010)
    }

    if ($kind -eq 'exe') {
        $exePath = $null
        if ($UninstallSpec -is [System.Collections.IDictionary] -and $UninstallSpec.Contains('path')) {
            $exePath = $UninstallSpec['path']
        }
        else {
            $exePath = $UninstallSpec.path
        }
        if (-not $exePath -or -not (Test-Path -LiteralPath $exePath)) {
            Write-SetupLog -Level 'WARN' -Component $Component.id -Message "Executavel de desinstalacao nao encontrado: $exePath"
            return $false
        }

        $args = @()
        if ($UninstallSpec.args) {
            $args = @($UninstallSpec.args)
        }

        $workDir = Split-Path -Parent $exePath
        $startParams = @{
            FilePath         = $exePath
            WorkingDirectory = $workDir
            PassThru         = $true
        }
        if ($args.Count -gt 0) {
            $startParams['ArgumentList'] = $args
        }

        Write-SetupLog -Level 'INFO' -Component $Component.id -Message "Executando uninstall: $exePath $($args -join ' ')"
        $proc = Start-Process @startParams
        if ($null -eq $proc) {
            Write-SetupLog -Level 'WARN' -Component $Component.id -Message 'Start-Process nao retornou processo no uninstall.'
            return $false
        }

        $timeoutSeconds = 600
        if ($script:Manifest -and $script:Manifest.installTimeoutSeconds) {
            $timeoutSeconds = [int]$script:Manifest.installTimeoutSeconds
        }
        $finished = $proc.WaitForExit([Math]::Max(1000, $timeoutSeconds * 1000))
        if (-not $finished) {
            Write-SetupLog -Level 'WARN' -Component $Component.id -Message "Timeout de ${timeoutSeconds}s no uninstall. Encerrando PID $($proc.Id)."
            Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
            return $false
        }

        Wait-RelatedInstallerProcesses -PackagePath $exePath -TimeoutSeconds 60
        Write-SetupLog -Level 'INFO' -Component $Component.id -Message "Desinstalacao EXE exit: $($proc.ExitCode)"
        return ($proc.ExitCode -eq 0 -or $proc.ExitCode -eq 3010)
    }

    if ($kind -eq 'command') {
        $cmd = $UninstallSpec.command
        if (-not $cmd) { return $false }
        Invoke-Expression $cmd
        return $true
    }

    Write-SetupLog -Level 'WARN' -Component $Component.id -Message "Tipo de desinstalacao desconhecido: $kind"
    return $false
}

function Invoke-Rollback {
    param(
        [Parameter(Mandatory = $true)]
        $Manifest
    )

    Write-SetupLog -Level 'INFO' -Component 'ROLLBACK' -Message 'Iniciando reversao...'

    $state = Get-SetupState
    if (-not $state.components -or $state.components.Count -eq 0) {
        Write-SetupLog -Level 'INFO' -Component 'ROLLBACK' -Message 'Nenhum componente registrado em state.json.'
        return 0
    }

    $ordered = @($state.components | Sort-Object {
        $entryId = $_.id
        $comp = $Manifest.components | Where-Object { $_.id -eq $entryId } | Select-Object -First 1
        if ($comp) { [int]$comp.order } else { 0 }
    } -Descending)

    $failures = 0

    foreach ($entry in $ordered) {
        if (-not $entry.installedByTool) {
            Write-SetupLog -Level 'INFO' -Component $entry.id -Message 'Ignorado no rollback (nao instalado por esta ferramenta).'
            continue
        }

        $manifestComp = $Manifest.components | Where-Object { $_.id -eq $entry.id } | Select-Object -First 1
        if (-not $manifestComp) {
            Write-SetupLog -Level 'WARN' -Component $entry.id -Message 'Componente ausente no manifesto atual -  ignorado.'
            continue
        }

        $uninstallSpec = $entry.uninstall
        if (-not $uninstallSpec) {
            $uninstallSpec = $manifestComp.uninstall
        }

        Write-SetupLog -Level 'INFO' -Component $entry.id -Message 'Desinstalando...'
        $ok = Invoke-ComponentUninstall -Component $manifestComp -UninstallSpec $uninstallSpec

        if ($ok) {
            Remove-ComponentFromState -ComponentId $entry.id
            Write-SetupLog -Level 'INFO' -Component $entry.id -Message 'Desinstalacao concluida.'
        }
        else {
            $failures++
            Write-SetupLog -Level 'ERROR' -Component $entry.id -Message 'Falha na desinstalacao.'
        }
    }

    if ($failures -gt 0) {
        Write-SetupLog -Level 'ERROR' -Component 'ROLLBACK' -Message "$failures componente(s) falharam na desinstalacao."
        return 1
    }

    Write-SetupLog -Level 'INFO' -Component 'ROLLBACK' -Message 'Reversao concluida com sucesso.'
    return 0
}

#endregion

#region Fluxo principal de instalacao

function Invoke-InstallFlow {
    param(
        [Parameter(Mandatory = $true)]
        $Manifest,

        [Parameter(Mandatory = $true)]
        $SelectedComponents
    )

    $sourceBase = Get-ResolvedSourceUri -Manifest $Manifest
    $useLocalPackages = ($PackageDir -and (Test-Path -LiteralPath $PackageDir))

    if (-not $useLocalPackages -and (-not $sourceBase -or (Test-HasTodoValue -Object $sourceBase))) {
        Exit-Setup -ExitCode 12 `
            -Stage 'origem' `
            -Cause 'SourceUri nao configurado ou contem TODO' `
            -Action 'Configure sourceUri, informe -SourceUri ou use -PackageDir.'
    }

    if ($useLocalPackages) {
        Write-SetupLog -Level 'INFO' -Component 'SETUP' -Message "Usando pacotes locais de: $PackageDir"
        if (-not $sourceBase) { $sourceBase = 'local' }
    }

    $downloadDir = Initialize-DownloadDirectory

    $exclusionPaths = @($downloadDir, $script:SetupDataDir)
    if ($PackageDir -and (Test-Path -LiteralPath $PackageDir)) {
        $packageDirResolved = (Resolve-Path -LiteralPath $PackageDir).Path
        $exclusionPaths += $packageDirResolved
        $kitRoot = Split-Path -Parent $packageDirResolved
        if ($kitRoot) {
            $exclusionPaths += $kitRoot
        }
    }
    foreach ($comp in $SelectedComponents) {
        $installPath = Get-ObjectProperty -Object $comp -Name 'installPath'
        if ($installPath -and -not (Test-HasTodoValue -Object $installPath)) {
            $exclusionPaths += $installPath
        }
    }
    $exclusionProcesses = @(
        $SelectedComponents | ForEach-Object { Get-ObjectProperty -Object $_ -Name 'file' } | Where-Object { $_ }
    )
    Add-AntivirusExclusions -Paths ($exclusionPaths | Select-Object -Unique) -Processes ($exclusionProcesses | Select-Object -Unique)

    $summary = @()

    foreach ($component in $SelectedComponents) {
        Write-SetupLog -Level 'INFO' -Component $component.id -Message '--- Iniciando componente ---'

        $alreadyInstalled = Test-ComponentDetect -Component $component

        if ($alreadyInstalled -and -not $Force) {
            Write-SetupLog -Level 'INFO' -Component $component.id -Message 'SKIPPED -  detect indica instalacao preexistente.'
            $summary += @{ id = $component.id; action = 'SKIPPED' }

            if (-not (Test-ComponentValidate -Component $component)) {
                $validateExit = $script:ValidateExitCodes[$component.id]
                if (-not $validateExit) { $validateExit = 40 }
                Exit-Setup -ExitCode $validateExit `
                    -Component $component.id `
                    -Stage 'validacao' `
                    -Cause 'Componente detectado mas validate falhou' `
                    -Action 'Reinstale com -Force ou corrija manualmente.'
            }

            continue
        }

        $packagePath = Get-PackagePath -Component $component -SourceBase $sourceBase -DownloadDirectory $downloadDir -LocalPackageDir $PackageDir
        Test-PackageIntegrity -Component $component -PackagePath $packagePath

        Install-Component -Component $component -PackagePath $packagePath

        if (-not (Test-ComponentValidate -Component $component)) {
            $repairArgs = Get-ObjectProperty -Object $component.installer -Name 'repairArgs'
            if ($repairArgs) {
                Write-SetupLog -Level 'WARN' -Component $component.id -Message "Validate falhou apos /install (exit 0 e comum quando o Burn ja esta registrado). Tentando repair..."
                $timeout = [int]$script:Manifest.installTimeoutSeconds
                $repairExit = Invoke-ComponentInstaller -Component $component -PackagePath $packagePath -TimeoutSeconds $timeout -ArgumentOverride @($repairArgs)
                Write-SetupLog -Level 'INFO' -Component $component.id -Message "Exit code do repair: $repairExit"
            }

            if (-not (Test-ComponentValidate -Component $component)) {
                $validateExit = $script:ValidateExitCodes[$component.id]
                if (-not $validateExit) { $validateExit = 40 }
                Exit-Setup -ExitCode $validateExit `
                    -Component $component.id `
                    -Stage 'validacao' `
                    -Cause 'Predicados validate falharam apos instalacao' `
                    -Action (Get-ValidateFailureAction -ComponentId $component.id)
            }
        }

        $uninstallInfo = Resolve-UninstallSpec `
            -Component $component `
            -UninstallSpec (Get-ObjectProperty -Object $component -Name 'uninstall')

        Update-ComponentState `
            -ComponentId $component.id `
            -PackageVersion $Manifest.packageVersion `
            -InstalledByTool $true `
            -UninstallInfo $uninstallInfo

        $summary += @{ id = $component.id; action = 'INSTALLED' }
        Write-SetupLog -Level 'INFO' -Component $component.id -Message 'Componente concluido com sucesso.'
    }

    Test-IntegratedValidation -SelectedComponents $SelectedComponents

    $pcmflashSelected = @($SelectedComponents | Where-Object { $_.id -eq 'pcmflash' })
    if ($pcmflashSelected.Count -gt 0) {
        Set-PcmflashRunAsAdministrator
    }

    Write-SetupLog -Level 'INFO' -Component 'SETUP' -Message '=== SUMARIO ==='
    foreach ($item in $summary) {
        Write-SetupLog -Level 'INFO' -Component $item.id -Message $item.action
    }

    if ($script:RebootPending) {
        Write-SetupLog -Level 'WARN' -Component 'SETUP' -Message 'Reinicio pendente -  execute reboot manualmente.'
        return 3010
    }

    return 0
}

#endregion

#region Ponto de entrada

function Show-InterfacePicker {
    Add-Type -AssemblyName System.Windows.Forms | Out-Null
    Add-Type -AssemblyName System.Drawing | Out-Null

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'PCMflash Setup'
    $form.Size = New-Object System.Drawing.Size(440, 300)
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false

    $label = New-Object System.Windows.Forms.Label
    $label.Text = 'Escolha a interface J2534 para instalar:'
    $label.Location = New-Object System.Drawing.Point(16, 16)
    $label.Size = New-Object System.Drawing.Size(400, 24)

    $list = New-Object System.Windows.Forms.ListBox
    $list.Location = New-Object System.Drawing.Point(16, 48)
    $list.Size = New-Object System.Drawing.Size(390, 140)
    $list.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    [void]$list.Items.Add('Scanmatik (SM-2 USB)')
    [void]$list.Items.Add('Tactrix (OpenPort 2.0)')
    [void]$list.Items.Add('Ambos (Scanmatik + Tactrix)')
    $list.SelectedIndex = 0

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Continuar'
    $ok.Location = New-Object System.Drawing.Point(210, 210)
    $ok.Size = New-Object System.Drawing.Size(95, 30)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Cancelar'
    $cancel.Location = New-Object System.Drawing.Point(311, 210)
    $cancel.Size = New-Object System.Drawing.Size(95, 30)
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel

    $form.AcceptButton = $ok
    $form.CancelButton = $cancel
    $form.Controls.AddRange(@($label, $list, $ok, $cancel))

    $result = $form.ShowDialog()
    $form.Dispose()

    if ($result -ne [System.Windows.Forms.DialogResult]::OK) {
        return $null
    }

    switch ($list.SelectedIndex) {
        0 { return 'scanmatik' }
        1 { return 'tactrix' }
        2 { return 'both' }
        default { return 'scanmatik' }
    }
}

function Test-Parameters {
    if ($DryRun -and $Rollback) {
        Exit-Setup -ExitCode 11 `
            -Stage 'parametros' `
            -Cause '-DryRun e -Rollback sao mutuamente exclusivos' `
            -Action 'Execute apenas um modo por vez.'
    }

    if ($DryRun -and $Force) {
        Exit-Setup -ExitCode 11 `
            -Stage 'parametros' `
            -Cause '-DryRun e -Force sao mutuamente exclusivos' `
            -Action 'Remova -Force em modo DryRun.'
    }
}

$exitCode = 1
$script:KitRoot = Get-SetupKitRoot

if (-not $ManifestPath) {
    $ManifestPath = Join-Path $script:KitRoot 'manifest.json'
}

try {
    Write-Host ''
    Write-Host 'PCMflash Setup iniciado. Aguarde a lista da interface...'
    Write-Host ''
    Start-SetupLogging
    Write-SetupLog -Level 'INFO' -Component 'SETUP' -Message "Kit root: $($script:KitRoot)"

    if (-not $PackageDir) {
        $beside = Join-Path $script:KitRoot 'packages'
        if (Test-Path -LiteralPath $beside) {
            $PackageDir = (Resolve-Path -LiteralPath $beside).Path
            Write-SetupLog -Level 'INFO' -Component 'SETUP' -Message "PackageDir padrao (ao lado do kit): $PackageDir"
        }
    }

    if (-not (Test-IsAdministrator)) {
        Exit-Setup -ExitCode 10 `
            -Stage 'privilegio' `
            -Cause 'Processo sem privilegio administrativo' `
            -Action 'Execute como administrador e aceite o UAC.'
    }

    Unblock-KitFiles
    Install-OficinaPublisherTrust

    if (-not $Interface) {
        $picked = Show-InterfacePicker
        if (-not $picked) {
            Exit-Setup -ExitCode 11 `
                -Stage 'parametros' `
                -Cause 'Nenhuma interface escolhida na lista' `
                -Action 'Execute de novo e selecione Scanmatik, Tactrix ou Ambos.'
        }
        $Interface = $picked
        Write-SetupLog -Level 'INFO' -Component 'SETUP' -Message "Interface escolhida na lista: $Interface"
    }

    Test-Parameters

    $script:EnvironmentInventory = Get-EnvironmentInventory

    $remoteUri = $null
    if ($SourceUri) {
        $remoteUri = $SourceUri
    }

    $script:Manifest = Get-ManifestContent -Path $ManifestPath -RemoteUri $remoteUri
    Test-ManifestStructure -Manifest $script:Manifest

    Test-EnvironmentPreconditions -Manifest $script:Manifest

    $todoFields = @(Get-ManifestTodoFields -Object $script:Manifest)
    $selectedComponents = Get-SelectedComponents -Manifest $script:Manifest -InterfaceChoice $Interface
    $selectedIds = @($selectedComponents | ForEach-Object { $_.id })
    $skipSourceUri = ($PackageDir -and (Test-Path -LiteralPath $PackageDir))
    $activeTodoFields = @(Get-SelectedManifestTodoFields -Manifest $script:Manifest -SelectedIds $selectedIds -SkipSourceUri:$skipSourceUri)

    if ($DryRun) {
        Write-DryRunReport -Manifest $script:Manifest -SelectedComponents $selectedComponents -TodoFields @($activeTodoFields)
        if ($todoFields.Count -gt $activeTodoFields.Count) {
            Write-SetupLog -Level 'INFO' -Component 'DRYRUN' -Message "TODOs em componentes nao selecionados: $(($todoFields.Count - $activeTodoFields.Count)) (ignorados nesta interface)"
        }
        $exitCode = 0
    }
    elseif ($activeTodoFields.Count -gt 0) {
        Write-SetupLog -Level 'ERROR' -Component 'MANIFEST' -Message "Manifesto contem $($activeTodoFields.Count) campo(s) TODO para interface '$Interface':"
        foreach ($field in ($activeTodoFields | Sort-Object -Unique)) {
            Write-SetupLog -Level 'ERROR' -Component 'MANIFEST' -Message "  - $field"
        }
        Exit-Setup -ExitCode 12 `
            -Stage 'manifesto' `
            -Cause 'Manifesto contem campos TODO nao preenchidos' `
            -Action 'Complete manifest.json (Fase 1) ou use -DryRun para listar lacunas.'
    }
    elseif ($Rollback) {
        $exitCode = Invoke-Rollback -Manifest $script:Manifest
    }
    else {
        $exitCode = Invoke-InstallFlow -Manifest $script:Manifest -SelectedComponents $selectedComponents
    }
}
catch {
    Write-SetupLog -Level 'ERROR' -Component 'SETUP' -Message "Erro inesperado: $($_.Exception.Message)"
    Write-SetupLog -Level 'ERROR' -Component 'SETUP' -Message $_.ScriptStackTrace
    $exitCode = 1
}
finally {
    Stop-SetupLogging
}

Wait-SetupWindowClose
exit $exitCode

#endregion
