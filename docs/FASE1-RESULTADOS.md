# Fase 1 — Resultados do levantamento (bancada 2026-08-31)

**Fonte bruta:** [fase1/levantamento_20260831-171327.json](fase1/levantamento_20260831-171327.json)  
**Manifesto atualizado:** [../manifest.json](../manifest.json)

---

## Resumo

| Componente | Predicados | SHA-256 | Silent args | Uninstall | Status |
|------------|:----------:|:-------:|:-----------:|:---------:|--------|
| grd | OK | OK | `/quiet /norestart` (retestar sem Hidden) | OK | Quase pronto |
| scanmatik | OK | OK | Inno (validar VM) | OK | Quase pronto |
| tactrix | OK | OK | `/S` (NSIS no exe) | `OpenECU\OpenPort 2.0\uninstall.exe /S` | Preenchido 2026-09-11 |
| pcmflash | OK | OK | OK (strings no exe) | OK | Quase pronto |
| sourceUri | — | — | — | — | **TODO** (ignorado com `-PackageDir`) |

---

## J2534 — vendors confirmados

| Interface | Vendor exato (subchave PassThruSupport.04.04) | DLL |
|-----------|-----------------------------------------------|-----|
| Scanmatik SM-2 | `Scanmatik - SM2 USB` | `C:\Program Files (x86)\Scanmatik\smj2534.dll` |
| Tactrix Openport 2.0 | `Tactrix Inc. - OpenPort 2.0 J2534 ISO/CAN/VPW/PWM` | `C:\WINDOWS\SysWOW64\op20pt32.dll` |

---

## HardwareID PnP

| Dispositivo | hardwareId | optional |
|-------------|------------|:--------:|
| Scanmatik SM-2 | `USB\VID_20A2&PID_0001` | true |
| Tactrix Openport 2.0 | `USB\VID_0403&PID_CC4D` | true |
| Guardant dongle | `USB\VID_0A89&PID_0009` | true |

---

## Drivers (pnputil)

| Componente | originalName | providerName |
|------------|--------------|--------------|
| grd | grdusb.inf, grdkey.inf | Aktiv Company |
| scanmatik | smusb.inf | Scanmatik |
| tactrix | openport2.inf | Tactrix Inc. |

---

## Instaladores distribuidos (versao escolhida)

| Arquivo | SHA-256 |
|---------|---------|
| GrdDrivers.exe | `6e1bad895d4ec3c0b6bd76f8325a1dca165da303a6a14d79892c6b1aa410f94e` |
| Scanmatik_2.21.21_Setup.exe | `419f9b63bd3cca64e656286607672a9ac9bd74ae2cb2728888b318550680d02b` |
| pcmflash-1.4.8.exe | `f8dcaae61f0635b195637e9800872011c61e509e998d9a5d79688d1c63e0398b` |
| openport2_setup_1024820.exe | `9e51d8706ad1dd7cc40c86aa633834b83c9184034df86a4fb0f5af73e6d85d89` |

---

## Silent args

### PCMflash (confirmado no exe)

```
/SP- /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
```

### Scanmatik (Inno 5.5.7)

```
/SP- /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
```

Desinstalacao confirmada no registro: `unins000.exe /SILENT`

### GrdDrivers (WiX Burn — strings no exe)

Desinstalacao confirmada: `GrdDrivers.exe /uninstall /quiet`  
Instalacao observada no binario: `/quiet /norestart` (sem `/install`). `/repair` e `/passive` tambem existem no exe.

### Tactrix Openport 2.0

Motor NSIS confirmado no exe (`Nullsoft` + `/S`). Args: `/S`.  
Desinstalacao Tactrix: `C:\Program Files (x86)\OpenECU\OpenPort 2.0\uninstall.exe` `/S` (2026-09-11).

---

## Software ja instalado nesta bancada

| Produto | Versao | Caminho |
|---------|--------|---------|
| Guardant Drivers | 7.0.306.0 | Package Cache |
| Scanmatik | 2.21.21 | `C:\Program Files (x86)\Scanmatik\` |
| PCMflash | 1.4.8 | `C:\Program Files (x86)\PCMflash\` |

**Implicacao:** proximo teste de instalacao deve mostrar **SKIPPED** para os 3 componentes (idempotencia A2).

---

## TODOs restantes no manifesto

1. `sourceUri` — definir origem sem autenticacao (contornado: `packages\` ao lado do kit)
2. Silent grd/scanmatik/pcmflash — retestar em PC/VM limpa (ajuste 2026-09-08)
3. `tactrix.uninstall` — sem entrada no registro; investigar apos instalar limpo

---

## Proximo comando

**A3 PASS** (2026-09-08, bancada): exit 21, hash divergente, sem instalar.  
**A9 PASS** (2026-09-10, PC `supor`): rollback exit 0; GUID Grd resolvido para `{5b96b46a-...}`.  
**A10 PASS** (2026-09-10, PC `supor`): SKIPPED grd, INSTALLED scanmatik+pcmflash, exit 0.  
**A11 PASS** (2026-09-10, PC `supor`): 24 logs, 0 credencial/token/URI autenticada.

Pendentes de aceitacao: A8 (HVCI), A12 (both). Assinatura Authenticode do `.exe` pendente.

**Fase 5:** `pcmflash-setup.exe` gerado e validado no `supor` (SKIPPED x3, exit 0). Kit: exe + manifest.json + packages\ ao lado. Assinatura Authenticode pendente.

**Com VM — A1 formal:** ver [TESTE-A1-VM.md](TESTE-A1-VM.md)
