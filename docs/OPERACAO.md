# Operacao — Instalador PCMflash

Guia pratico para execucao, diagnostico e reversao.

---

## Pre-requisitos

| Item | Requisito |
|------|-----------|
| SO | Windows 10 22H2 / Windows 11 23H2–24H2, x64 |
| PowerShell | 5.1 (Desktop) |
| Privilegio | Administrador (UAC) |
| Rede | Internet na execucao normal |
| Manifesto | Sem `TODO` nos componentes da `-Interface` escolhida (ou use `-DryRun` / `-PackageDir`) |

---

## Sintaxe

```
installer.ps1 [-Interface <tactrix|scanmatik|both>]
              [-ManifestPath <caminho>]
              [-SourceUri <uri>]
              [-LogPath <caminho>]
              [-Force]
              [-DryRun]
              [-Rollback]
              [-SkipAvExclusion]
```

---

## Parametros

| Parametro | Obrigatorio | Default | Descricao |
|-----------|:-----------:|---------|-----------|
| `-Interface` | Sim | — | Interface J2534 alvo |
| `-ManifestPath` | Nao | `.\manifest.json` | Caminho do manifesto local |
| `-SourceUri` | Nao | `sourceUri` do manifesto | Base URL dos pacotes |
| `-LogPath` | Nao | `C:\ProgramData\OficinaBinaria\pcmflash-setup` | Diretorio de log |
| `-Force` | Nao | false | Reinstala mesmo se `detect` for true |
| `-DryRun` | Nao | false | Diagnostico sem alterar sistema |
| `-Rollback` | Nao | false | Desinstala o que a ferramenta instalou |
| `-SkipAvExclusion` | Nao | false | Nao altera exclusoes do Defender |
| `-PackageDir` | Nao | — | Pasta local com `.exe`; usado antes do download remoto |

### Modos mutuamente exclusivos

- `-DryRun` + `-Force` → `exit 11`
- `-DryRun` + `-Rollback` → `exit 11`
- Execucao normal nao combina com DryRun ou Rollback

---

## Cenarios de uso

### 1. Diagnosticar antes de instalar (recomendado)

```powershell
.\installer.ps1 -Interface scanmatik -DryRun
# Com pacotes locais (Fase 1 / sem sourceUri):
.\installer.ps1 -Interface scanmatik -PackageDir .\packages -DryRun
```

Retorna inventario, componentes planejados e lista de campos `TODO`. Exit 0.

### 2. Instalacao completa (pos-Fase 1)

```powershell
.\installer.ps1 -Interface scanmatik -PackageDir .\packages
```

Ordem: GrdDrivers → Scanmatik → PCMflash.  
Em maquina ja instalada: SKIPPED. Em VM limpa: INSTALLED (teste A1).

### 3. Reinstalar componente especifico

```powershell
.\installer.ps1 -Interface scanmatik -Force
```

### 4. Reverter instalacao da ferramenta

```powershell
.\installer.ps1 -Interface scanmatik -Rollback
```

Remove apenas entradas com `installedByTool: true` em `state.json`.

### 5. Ambiente gerenciado (sem tocar no Defender)

```powershell
.\installer.ps1 -Interface scanmatik -SkipAvExclusion
```

---

## Log

- **Formato de linha:** `[ISO-8601] [NIVEL] [COMPONENTE] mensagem`
- **Niveis:** INFO, WARN, ERROR
- **Arquivo:** `<LogPath>\pcmflash-setup_<yyyyMMdd-HHmmss>.log`
- **Conteudo:** inventario, decisoes detect, comandos, exit codes, validate, sumario

### O que NAO aparece no log

- Credenciais
- Tokens
- URIs com autenticacao

---

## Arquivo de estado

**Caminho:** `C:\ProgramData\OficinaBinaria\pcmflash-setup\state.json`

```json
{
  "packageVersion": "2026.08",
  "components": [
    {
      "id": "grd",
      "packageVersion": "2026.08",
      "timestamp": "2026-08-26T17:00:00",
      "installedByTool": true,
      "uninstall": { "kind": "exe", "path": "...", "args": ["..."] }
    }
  ]
}
```

Usado exclusivamente para rollback. Instalacoes preexistentes (detect true, nao instaladas pela ferramenta) nao geram entrada ou geram `installedByTool: false`.

---

## Empacotamento em EXE (Fase 5)

O `.exe` e o `installer.ps1` compilado (PS2EXE). **Nao embute** `packages\`. O kit no cliente e:

```
pcmflash-kit\
  pcmflash-setup.exe
  installer.ps1
  manifest.json
  packages\
    GrdDrivers.exe
    Scanmatik_2.21.21_Setup.exe
    Scanmatik_2.21.22_Setup.exe
    pcmflash-1.2.0.exe
```

O PCMflash 1.2.0 instala em `C:\Program Files (x86)\PCMflash120` e **nao** substitui o PCMflash original em `C:\Program Files (x86)\PCMflash`. No cliente, abrir o atalho `PCMflash 1.2.0` e clicar **Nao** na tela de update.

```powershell
.\build\build-exe.ps1
.\scripts\preparar-kit-vm.ps1 -Destino C:\pcmflash-kit
```

No cliente (admin):

```powershell
C:\pcmflash-kit\pcmflash-setup.exe -Interface scanmatik
```

`PackageDir` e `manifest.json` sao achados ao lado do `.exe`.

### Sem alerta SmartScreen

O `.exe` e assinado com o certificado da oficina (autoassinado). O Windows so para de avisar depois de **confiar** nesse certificado no PC:

```powershell
# Uma vez por estacao (admin), depois o exe:
C:\pcmflash-kit\confiar-certificado-oficina.ps1
C:\pcmflash-kit\pcmflash-setup.exe -Interface scanmatik
```

Isso importa o `.cer` em TrustedPublisher + Root e remove a marca de internet (USB/download). O UAC de administrador **continua** — o setup precisa dele.

A chave privada nao vai no kit. Fica em `Cert:\CurrentUser\My` da maquina que gera o `.exe`.

Parametros do build: `-ScriptPath`, `-OutputPath`, `-IconPath`.

---

## Solucao de problemas rapida

| Sintoma | Codigo provavel | Acao |
|---------|-----------------|------|
| UAC nao aceito / sem admin | 10 | Executar PowerShell como administrador |
| PowerShell parado em `Executando instalador` GrdDrivers | — | WiX Burn pode nao encerrar. Atualize `installer.ps1` (timeout). Encerre `GrdDrivers.exe` no Gerenciador de Tarefas se a sessao antiga ainda estiver presa |
| GrdDrivers instalado mas nao aparece no Gerenciador de dispositivos | 0 | Normal sem dongle USB Guardant. Confirmacao e `pnputil` / predicados `driver` |
| Download falhou | 20 | Verificar rede e SourceUri |
| Hash divergente | 21 | Pacote corrompido ou sha256 desatualizado |
| Driver assinatura recusada | 42 | Ver Secure Boot / HVCI no log |
| Interface nao conectada | 0 + WARN | Normal — nao e falha de instalacao |
| Reinicio necessario | 3010 | Reiniciar manualmente e validar |

Detalhes: [CODIGOS-SAIDA.md](CODIGOS-SAIDA.md)
