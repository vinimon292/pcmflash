# Manifesto — Contrato `manifest.json`

Referencia do arquivo de configuracao que liga o instalador aos pacotes de terceiros.

**Esquema JSON:** [manifest.schema.json](../manifest.schema.json)  
**Estado atual:** esqueleto v2026.08 com campos `TODO`

---

## Principios

1. **Nenhum valor volatil de terceiros no script** — silent args, registro, SHA-256 moram aqui.
2. Campo com valor `TODO` ou prefixo `TODO-` → manifesto **rejeitado** em execucao normal (`exit 12`).
3. Em `-DryRun`, campos `TODO` sao **aceitos** e listados no relatorio.
4. `detect` decide se ja instalado; `validate` confirma sucesso — listas independentes.

---

## Estrutura raiz

| Campo | Tipo | Obrigatorio | Descricao |
|-------|------|:-----------:|-----------|
| `schemaVersion` | int | Sim | Versao do esquema (atual: 1) |
| `packageVersion` | string | Sim | Versao logica do pacote (ex.: `2026.08`) |
| `sourceUri` | string | Sim | URL base dos pacotes (sem autenticacao) |
| `minFreeDiskBytes` | int | Nao | Espaco minimo em C: (default impl.: 2 GB) |
| `downloadTimeoutSeconds` | int | Nao | Timeout download (default: 600) |
| `installTimeoutSeconds` | int | Nao | Timeout instalador (default: 600) |
| `components` | array | Sim | Lista de componentes |

---

## Estrutura de componente

| Campo | Tipo | Obrigatorio | Descricao |
|-------|------|:-----------:|-----------|
| `id` | string | Sim | Identificador: `grd`, `scanmatik`, `tactrix`, `pcmflash` |
| `displayName` | string | Sim | Nome legivel para log |
| `file` | string | Sim | Nome do arquivo na origem |
| `sha256` | string | Sim | Hash SHA-256 lowercase |
| `order` | int | Sim | Ordem de instalacao |
| `requiredFor` | string[] | Sim | Interfaces que exigem este componente |
| `installer` | object | Sim | Configuracao do instalador |
| `detect` | predicate[] | Sim | Predicados de deteccao |
| `validate` | predicate[] | Sim | Predicados pos-instalacao |
| `uninstall` | object | Sim | Metodo de reversao |
| `pnpDevices` | object[] | Nao | Validacao hardware (interfaces) |
| `driverInf` | string | Nao | Caminho `.inf` relativo se kind=inf |
| `installPath` | string | Nao | Diretorio de instalacao (Inno `/DIR=` e exclusao AV) |
| `coexistWithExisting` | bool | Nao | Se true, nao desinstala/sobrescreve outro produto com o mesmo nome (PCMflash original) |
| `shortcutName` | string | Nao | Nome do atalho quando `coexistWithExisting` esta ativo |

---

## Objeto `installer`

| Campo | Tipo | Descricao |
|-------|------|-----------|
| `kind` | string | `inno`, `nsis`, `msi`, `installshield`, `inf`, `burn`, `unknown` |
| `silentArgs` | string[] | Argumentos silenciosos |
| `repairArgs` | string[] | Opcional. Se validate falhar apos install (ex. WiX Burn ja registrado), tenta estes args |
| `successExitCodes` | int[] | Exit codes de sucesso (ex.: `[0]`) |
| `rebootExitCodes` | int[] | Exit codes que indicam reboot (ex.: `[3010]`) |

Se `kind = unknown`, o instalador executa com `silentArgs` e sucesso e determinado apenas por `validate`.

Se `kind = inf`, preferir `pnputil /add-driver ... /install /subdirs`.

---

## Predicados

### registry

```json
{ "type": "registry", "path": "HKLM:\\SOFTWARE\\...", "name": "Valor", "expectedValue": "..." }
```

### file

```json
{ "type": "file", "path": "C:\\Program Files\\...", "minVersion": "1.0.0.0" }
```

### service

```json
{ "type": "service", "name": "NomeServico", "state": "Running" }
```

### driver

```json
{ "type": "driver", "originalName": "nome.inf", "providerName": "Fornecedor" }
```

### j2534

```json
{ "type": "j2534", "vendor": "Scanmatik" }
```

Verifica:

1. Subchave em `HKLM\SOFTWARE\WOW6432Node\PassThruSupport.04.04\<Vendor>`
2. Valor `FunctionLibrary` aponta para DLL existente

---

## Objeto `uninstall`

| kind | Campos |
|------|--------|
| `exe` | `path`, `args[]` |
| `msi` | `productCode`, `args[]` |
| `command` | `command` (string PowerShell) |

---

## Objeto `pnpDevices`

```json
{
  "hardwareId": "USB\\VID_xxxx",
  "optional": true
}
```

- `optional: true` — dispositivo ausente gera WARN, nao erro (criterio A7)
- Code 52 / 43 tratados pelo instalador (ver CODIGOS-SAIDA.md)

---

## Componentes atuais (esqueleto)

| id | order | requiredFor | Prioridade Fase 1 |
|----|:-----:|-------------|-------------------|
| grd | 1 | tactrix, scanmatik, both | Alta |
| scanmatik | 2 | scanmatik, both | **Prioritaria** |
| tactrix | 2 | tactrix, both | Apos Scanmatik |
| pcmflash | 3 | todas | Alta |

---

## Validacao estrutural

```powershell
# Exemplo futuro com ajv-cli ou similar
# Get-Content manifest.json | Validate-Json -Schema manifest.schema.json
```

Procedimento de preenchimento: [FASE1-CHECKLIST.md](../FASE1-CHECKLIST.md)

---

## Historico de alteracoes do manifesto

| Versao | Data | Alteracao |
|--------|------|-----------|
| 2026.08 | 2026-08-26 | Esqueleto inicial com TODOs |

Registrar toda alteracao tambem em [CHANGELOG.md](CHANGELOG.md).
