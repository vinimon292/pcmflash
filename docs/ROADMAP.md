# Roadmap — Proximos passos

**Ultima atualizacao:** 2026-09-10  
**Status atual:** A1 silent PASS. A2/A3/A4/A5/A6/A7/A9/A10/A11 PASS. Pendentes: A8, A12.

---

## O que ja esta pronto

- [x] Instalador base (`installer.ps1`) — fluxo, log, predicados, rollback
- [x] Manifesto preenchido para `grd` / `scanmatik` / `pcmflash` (tactrix e sourceUri ainda TODO)
- [x] Documentacao de analise (`docs/`)
- [x] **A5** DryRun — exit 0 (2026-08-31, maquina real)
- [x] **A4** bloqueio TODO — exit 12 (2026-08-31, maquina real)
- [x] **A6** sem admin — exit 10 (2026-08-26)
- [x] **A2** (bancada) — exit 0, SKIPPED x3 (2026-09-01)
- [x] **A1** (PC limpo, hibrido) — exit 0 apos UI; silent sozinho falhou (2026-09-03)
- [x] **A7** — WARN interface desconectada + exit 0 (mesmo log A1)
- [x] **A3** — hash corrompido, exit 21 antes de instalar (2026-09-08, bancada)
- [x] **A9** — rollback no PC `supor`: GUID Grd resolvido, exit 0 (2026-09-10)
- [x] **A10** — so grd preexistente: SKIPPED grd, INSTALLED scanmatik+pcmflash, exit 0 (2026-09-10)
- [x] **A11** — grep nos 24 logs do `supor`: 0 credencial/token/URI autenticada (2026-09-10)

---

## O que desenvolver agora (prioridade)

### Prioridade 1 — Fechar lacunas do manifesto

| # | Tarefa | Status |
|---|--------|--------|
| 1.1 | Silent args GrdDrivers / Inno | grd + scanmatik + pcmflash silent **PASS** (2026-09-08, PC supor). |
| 1.2–1.7 | Detect/validate/sha256 scanmatik+pcmflash+grd | Feito na bancada |
| 1.8 | SourceUri definitivo | TODO (contornado com `-PackageDir`) |
| 1.9 | Teste §12.1 GrdDrivers | Pendente |

---

### Prioridade 2 — Primeiro fluxo feliz em VM limpa (A1)

Playbook: [TESTE-A1-VM.md](TESTE-A1-VM.md)

```powershell
.\scripts\preparar-kit-vm.ps1 -Destino D:\pcmflash-kit
# Na VM (admin):
.\installer.ps1 -Interface scanmatik -PackageDir .\packages -DryRun
.\installer.ps1 -Interface scanmatik -PackageDir .\packages
# Meta: INSTALLED x3, exit 0 ou 3010
```

Enquanto a VM nao estiver pronta, A3 nesta bancada (nao instala):

```powershell
.\scripts\teste-a3-integridade.ps1
# Meta: exit 21
```

---

### Prioridade 3 — Robustez (v0.5)

| Teste | O que valida |
|-------|--------------|
| A2 | Idempotencia (SKIPPED) |
| A3 | SHA-256 corrompido → exit 21 |
| A7 | Scanmatik desconectado → exit 0 + WARN |
| A9 | Rollback |
| A10 | Instalacao parcial preexistente |

---

### Prioridade 4 — Tactrix + both (A12)

Silent args NSIS `/S` preenchidos. Uninstall: `OpenECU\OpenPort 2.0\uninstall.exe /S`.
Validate apos `/S` endurecido em 2026-10-15 (espera dpinst, retry, J2534 WOW64, `openport2.inf` opcional).

---

### Prioridade 5 — v1.0

- [x] Empacotar: `.\build\build-exe.ps1` + `PackageDir` padrao ao lado do exe (2026-09-10)
- [x] Smoke A2 no `.exe` (PC `supor`, SKIPPED x3, exit 0)
- [x] Assinar `.exe` com certificado da oficina + script de confianca no cliente (2026-09-10)
- [ ] Certificado comercial/EV (opcional; some SmartScreen sem instalar .cer)
- [ ] VM limpa para A1 formal com o `.exe`
- [x] Matriz A1–A11 (A8/A12 fora do kit Scanmatik)

---

## O que NAO desenvolver agora

| Item | Motivo |
|------|--------|
| Reescrever installer.ps1 | Base validada — problema e manifesto vazio |
| Empacotar .exe | Prematuro sem fluxo feliz |
| Automatizar Avast | Documentar exclusao manual; exit 50 ja existe |
| VM limpa agora | Bancada atual e melhor para Fase 1 |

---

## Dados ja uteis da sessao 2026-08-31

Copiar para manifest quando iniciar Fase 1:

```
Scanmatik HardwareID : USB\VID_20A2&PID_0001
Tactrix HardwareID   : USB\VID_0403&PID_CC4D
Guardant dongle      : USB\VID_0A89&PID_0009
AV terceiros         : Avast (exclusao manual necessaria)
```

Comandos para capturar J2534 agora (PowerShell admin):

```powershell
Get-ChildItem 'HKLM:\SOFTWARE\WOW6432Node\PassThruSupport.04.04' |
  ForEach-Object {
    $p = Get-ItemProperty $_.PSPath
    [PSCustomObject]@{
      Vendor = $_.PSChildName
      FunctionLibrary = $p.FunctionLibrary
      DllExists = Test-Path $p.FunctionLibrary
    }
  }
```

---

## Criterio de "pronto para cliente"

1. manifest.json sem TODO
2. A1 PASS em VM limpa
3. A2, A7, A9 PASS
4. Documentacao atualizada (MATRIZ-TESTES, CHANGELOG, IMPLEMENTACAO-v0.2)
5. pcmflash-setup.exe assinado (opcional v1.0)
