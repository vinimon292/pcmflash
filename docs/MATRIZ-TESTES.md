# Matriz de testes — Criterios A1 a A12

Rastreio dos criterios de aceitacao definidos em PCMFlash-Escopo.md §13.

**Legenda de status:**

| Status | Significado |
|--------|-------------|
| PASS | Executado e conforme |
| FAIL | Executado e nao conforme |
| PENDENTE | Nao executado ou bloqueado por pre-requisito |
| N/A | Nao aplicavel nesta versao |

**Versao under test:** v0.2 (Fase 1 parcial + PackageDir)  
**Ultima atualizacao:** 2026-09-10

---

## Matriz

| # | Teste | Resultado esperado | Status | Data | Evidencia / observacao |
|---|-------|-------------------|--------|------|------------------------|
| A1 | VM limpa, interface conectada, execucao unica | exit 0; PCMflash comunica | **PASS** (hibrido) | 2026-09-03 | PC Win11 limpo (usuario supor). Silent falhou; UI + rerun: SKIPPED x3, J2534 OK, exit 0 (log 172212). PCMflash abriu e listou Scanmatik. |
| A2 | Repetir A1 sem `-Force` | exit 0; log SKIPPED | **PASS** (bancada + A1) | 2026-09-03 | Bancada 2026-09-01; no PC A1 o rerun 172212 tambem foi SKIPPED x3 / exit 0 |
| A3 | Corromper 1 byte de pacote | exit 21 antes de instalar | **PASS** | 2026-09-08 | Bancada oficina. `teste-a3-integridade.ps1`: SHA `1c7e7090...` divergente, etapa integridade, A3 EXIT 21, script PASS 0. `packages\` original intacto. |
| A4 | Manifesto com TODO, execucao normal | exit 12, campo nomeado | **PASS** | 2026-08-31 | exit 12; 44 TODOs listados; log 170203 |
| A5 | Manifesto com TODO, `-DryRun` | exit 0, relatorio lacunas | **PASS** | 2026-08-31 | exit 0; inventario + 44 TODOs; log 164808 |
| A6 | Executar sem elevacao | exit 10, sem alteracao | **PASS** | 2026-08-26 | exit 10 confirmado |
| A7 | Instalacao sem interface conectada | exit 0 + WARN | **PASS** | 2026-09-03 | Mesmo log 172212: WARN HardwareID USB\VID_20A2&PID_0001 ausente; exit 0 |
| A8 | Win11 Secure Boot + HVCI, driver nao assinado | exit 42 | PENDENTE | — | Requer VM Win11 configurada |
| A9 | `-Rollback` apos A1 | Remove installedByTool=true | **PASS** | 2026-09-10 | PC `supor`. GUID do state era oficina; resolver achou `{5b96b46a-...}`. pcmflash → scanmatik → grd, exit 0. |
| A10 | Pre-instalado so grd | SKIPPED grd, completa resto | **PASS** | 2026-09-10 | PC `supor` apos A9 + grd ja presente. SKIPPED grd, INSTALLED scanmatik+pcmflash, exit 0. /DIR= 8.3 (`PROGRA~2`). WARN USB A7. |
| A11 | Grep log — sem credenciais/tokens | Nenhuma ocorrencia | **PASS** | 2026-09-10 | PC `supor`: 24 logs (02/09 a 10/09). Grep password/token/bearer/apikey/secret/URI com user:pass sem match. |
| A12 | Interface `both`, duas interfaces | Dois J2534 validos | PENDENTE | — | Fase 4 |

---

## Comandos de teste

### A6 (validado)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\installer.ps1 -Interface scanmatik
# Esperado: exit 10
```

### A5 pos-Fase 1 (admin + PackageDir)

```powershell
.\installer.ps1 -Interface scanmatik -PackageDir .\packages -DryRun
# Esperado: exit 0; detect INSTALADO em grd/scanmatik/pcmflash; 0 TODOs ativos (tactrix/sourceUri ignorados)
```

### A2 / idempotencia (admin + PackageDir)

```powershell
.\installer.ps1 -Interface scanmatik -PackageDir .\packages
# Esperado: exit 0; SKIPPED em grd, scanmatik, pcmflash (bancada ja instalada)
```

### A4 (admin necessario)

```powershell
.\installer.ps1 -Interface scanmatik
# Esperado: exit 12 + lista de campos TODO no log
```

### A5 (admin necessario)

```powershell
.\installer.ps1 -Interface scanmatik -DryRun
# Esperado: exit 0 + relatorio TODO + inventario
```

### A3 (admin — copia temporaria, nao altera packages\)

```powershell
.\scripts\teste-a3-integridade.ps1
# Esperado: exit 21; log SHA-256 divergente; nenhuma instalacao
```

### A9 (admin — so no PC onde o A1 instalou, nunca na oficina)

```powershell
C:\pcmflash-kit\installer.ps1 -Interface scanmatik -PackageDir C:\pcmflash-kit\packages -Rollback
# Esperado: exit 0; pcmflash → scanmatik → grd; Uninstall resolvido no GUID local
```

### A1 (VM limpa — ver docs/TESTE-A1-VM.md)

---

## Registro de execucao

Preencher apos cada sessao de teste em VM:

| Sessao | Data | VM / SO | Interface | Testes | Responsavel | Log |
|--------|------|---------|-----------|--------|-------------|-----|
| 1 | 2026-08-31 | Win11 Pro 26200 / bancada real | scanmatik | A4, A5 | bina1 | `%TEMP%\pcmflash-test-logs\pcmflash-setup_20260831-*.log` |

Relatorio detalhado: [SESSAO-TESTES-2026-08-31.md](SESSAO-TESTES-2026-08-31.md)

---

## Criterio de fechamento da Fase 4

Todos A1–A12 com status PASS ou N/A documentado, sem FAIL aberto.

Atualizar este arquivo e [CHANGELOG.md](CHANGELOG.md) a cada rodada de testes.
