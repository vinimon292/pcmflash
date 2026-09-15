# Fase 1 — Checklist de levantamento (Scanmatik prioritario)

Este documento guia o preenchimento do `manifest.json` apos testes em VM limpa.
Nao invente valores — registre apenas o observado em bancada.

**Documentacao relacionada:**

- [docs/MANIFESTO.md](docs/MANIFESTO.md) — referencia dos campos do manifesto
- [docs/MATRIZ-TESTES.md](docs/MATRIZ-TESTES.md) — registrar resultados apos preenchimento
- [docs/CHANGELOG.md](docs/CHANGELOG.md) — registrar versao do manifesto atualizado
- [docs/INDICE-DOCUMENTACAO.md](docs/INDICE-DOCUMENTACAO.md) — politica de documentacao

## Pre-requisitos da VM

- Windows 10 22H2 ou Windows 11 24H2 (x64)
- Snapshot limpo antes de cada instalador
- Scanmatik SM-2 disponivel (conectado e desconectado para testes A7)
- PowerShell 5.1 como administrador
- Copiar instaladores para pasta local da VM

## 1. Argumentos silenciosos de cada instalador

Para cada `.exe` (`GrdDrivers.exe`, setup Scanmatik, setup Tactrix, setup PCMflash):

```powershell
# Inspecionar ajuda
.\Instalador.exe /?
.\Instalador.exe /help
.\Instalador.exe -?

# Capturar strings (Sysinternals strings.exe ou similar)
strings.exe .\Instalador.exe | Select-String -Pattern 'silent|quiet|passive|verysilent|qn|S'
```

Registrar no manifesto:

- `installer.kind` — `inno`, `nsis`, `msi`, `installshield` ou `unknown`
- `installer.silentArgs` — argumentos validados em VM
- `installer.successExitCodes` — tipicamente `[0]`, confirmar
- `installer.rebootExitCodes` — tipicamente `[3010]`, confirmar
- `file` — nome exato do arquivo distribuido

## 2. Predicados detect e validate

Antes e depois de cada instalacao, capturar snapshot:

```powershell
# Registro — desinstalacao
Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall' |
    Get-ItemProperty | Select DisplayName, UninstallString, QuietUninstallString

# Registro — WOW64
Get-ChildItem 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall' |
    Get-ItemProperty | Select DisplayName, UninstallString

# Arquivos e servicos
Get-Service | Where-Object { $_.DisplayName -match 'Scanmatik|Guardant|PCM|Tactrix' }
Get-ChildItem 'C:\Program Files','C:\Program Files (x86)' -Recurse -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match 'Scanmatik|Grd|PCM|Tactrix' }

# Drivers publicados
pnputil /enum-drivers | Out-File C:\Temp\drivers-pos.txt
```

Mapear para o manifesto:

| Tipo | Campos |
|------|--------|
| `registry` | `path`, opcional `name`, `expectedValue` |
| `file` | `path`, opcional `minVersion` |
| `service` | `name`, opcional `state` |
| `driver` | `originalName` ou `providerName` |

`detect` — o que indica instalacao preexistente (idempotencia).
`validate` — o que confirma instalacao bem-sucedida.

## 3. Vendor J2534 (Scanmatik e Tactrix)

Com a interface instalada:

```powershell
Get-ChildItem 'HKLM:\SOFTWARE\WOW6432Node\PassThruSupport.04.04' |
    ForEach-Object {
        $p = Get-ItemProperty $_.PSPath
        [PSCustomObject]@{
            Vendor          = $_.PSChildName
            FunctionLibrary = $p.FunctionLibrary
            DllExists       = Test-Path $p.FunctionLibrary
        }
    }
```

Registrar em `validate`:

```json
{ "type": "j2534", "vendor": "<nome exato da subchave>" }
```

## 4. HardwareID / InstanceId PnP

Com Scanmatik conectado:

```powershell
Get-PnpDevice | Where-Object {
    $_.FriendlyName -match 'Scanmatik|SM-2|J2534' -or
    $_.InstanceId -match 'Scanmatik|SM'
} | Format-List FriendlyName, InstanceId, HardwareID, Status, Problem, Class
```

Registrar em `pnpDevices`:

```json
{ "hardwareId": "<HardwareID ou trecho do InstanceId>", "optional": true }
```

`optional: true` — dispositivo ausente gera WARN, nao erro (criterio A7).

## 5. Metodo de desinstalacao (rollback)

Apos instalacao, localizar entrada de desinstalacao:

```powershell
Get-ChildItem 'HKLM:\SOFTWARE\*\Microsoft\Windows\CurrentVersion\Uninstall\*',
              'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' |
    Get-ItemProperty |
    Where-Object { $_.DisplayName -match 'Scanmatik|Grd|PCM|Tactrix' } |
    Select DisplayName, UninstallString, QuietUninstallString, PSPath
```

Mapear para `uninstall`:

| kind | Campos |
|------|--------|
| `exe` | `path`, `args` |
| `msi` | `productCode`, `args` |
| `command` | `command` |

## 6. SHA-256 dos pacotes

```powershell
Get-FileHash .\GrdDrivers.exe -Algorithm SHA256
Get-FileHash .\SetupScanmatik.exe -Algorithm SHA256
# repetir para cada pacote
```

Registrar hash em minusculas no campo `sha256` de cada componente.

## 7. SourceUri e redistribuicao

- Definir `sourceUri` publico sem autenticacao
- Confirmar permissao de redistribuicao de cada pacote
- Atualizar `packageVersion` a cada release

## 8. Confirmacao GrdDrivers (§12.1)

Teste decisivo:

1. Instalar apenas Scanmatik (sem GrdDrivers) — PCMflash funciona?
2. Instalar GrdDrivers sem dongle — o que falha?
3. Remover dongle com tudo instalado — interface ou licenca PCMflash para?

Atualizar `requiredFor` de `grd` no manifesto conforme resultado.

## Validacao pos-preenchimento

```powershell
# DryRun — deve listar zero TODOs
.\installer.ps1 -Interface scanmatik -DryRun
# exit 0, nenhum campo TODO

# Execucao normal sem TODOs — deve prosseguir (VM limpa)
.\installer.ps1 -Interface scanmatik
# exit 0 ou 3010

# Idempotencia
.\installer.ps1 -Interface scanmatik
# exit 0, log com SKIPPED
```

## Matriz de rastreio

| Componente | silentArgs | detect | validate | j2534 vendor | HardwareID | uninstall | sha256 |
|------------|:----------:|:------:|:--------:|:------------:|:----------:|:---------:|:------:|
| grd | [ ] | [ ] | [ ] | n/a | n/a | [ ] | [ ] |
| scanmatik | [ ] | [ ] | [ ] | [ ] | [ ] | [ ] | [ ] |
| tactrix | [ ] | [ ] | [ ] | [ ] | [ ] | [ ] | [ ] |
| pcmflash | [ ] | [ ] | [ ] | n/a | n/a | [ ] | [ ] |
