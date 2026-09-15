# Sessao de testes — 2026-08-31 (maquina real / bancada)

**Responsavel:** bina1  
**Ambiente:** maquina real de bancada (nao VM limpa)  
**Interface testada:** scanmatik  
**Objetivo:** validar esqueleto do instalador (A4 + A5)

---

## Resumo executivo

| Teste | Comando | Exit code | Resultado |
|-------|---------|:---------:|:---------:|
| **A5** | `.\installer.ps1 -Interface scanmatik -DryRun` | **0** | **PASS** |
| **A4** | `.\installer.ps1 -Interface scanmatik` | **12** | **PASS** |

**Conclusao:** o esqueleto do instalador responde conforme especificado. Nenhuma instalacao ocorreu. O bloqueio em execucao normal e esperado (manifesto com 44 campos TODO).

---

## Pre-condicoes confirmadas

| Item | Valor |
|------|-------|
| Admin | True |
| SO | Microsoft Windows 11 Pro |
| Build | 26200 (10.0.26200) |
| Arquitetura | 64 bits / AMD64 |
| PowerShell | 5.1.26100.9168 |
| Dominio | WORKGROUP (PartOfDomain: False) |
| Secure Boot | False |
| HVCI | False |
| Test signing | False |
| Disco livre (C:) | ~222 GB (238390300672 bytes) |

---

## Antivirus detectado

| Produto | Impacto futuro |
|---------|----------------|
| Windows Defender | Exclusoes automaticas tentadas na execucao normal |
| **Avast Antivirus** | AV de terceiros — instalador emite WARN; falhas podem gerar **exit 50**; exclusao manual recomendada antes de instalar |

---

## Resultado A5 (DryRun)

**Log:** `C:\Users\bina1\AppData\Local\Temp\pcmflash-test-logs\pcmflash-setup_20260831-164808.log`

Comportamento observado:

- Inventario completo coletado
- Componentes selecionados: `grd` → `scanmatik` → `pcmflash`
- **44 campos TODO** listados no relatorio
- `sourceUri` com placeholder TODO (WARN)
- Predicados `detect` nao configurados para os 3 componentes (WARN)
- Relatorio encerrado com `FIM DO RELATORIO DRY-RUN (nenhuma alteracao realizada)`
- **Nenhuma alteracao no sistema**

---

## Resultado A4 (execucao normal bloqueada)

**Log:** `C:\Users\bina1\AppData\Local\Temp\pcmflash-test-logs\pcmflash-setup_20260831-170203.log`

Comportamento observado:

- Mesmo inventario coletado
- Manifesto rejeitado: `Manifesto contem 44 campo(s) TODO`
- Cada campo listado individualmente (components[0]..[3], sourceUri)
- **exit 12** com diagnostico: `Complete manifest.json (Fase 1) ou use -DryRun`
- **Nenhuma instalacao, download ou alteracao de sistema**

---

## Campos TODO pendentes (44 total)

Agrupados por componente — preencher na Fase 1:

| Componente | Campos faltantes |
|------------|------------------|
| **grd** | sha256, installer (kind, silentArgs), detect, validate, uninstall |
| **scanmatik** | file, sha256, installer, detect, validate (j2534 vendor + outro), pnpDevices.hardwareId, uninstall |
| **tactrix** | (presente no manifesto mas nao selecionado em scanmatik) — mesma estrutura |
| **pcmflash** | file, sha256, installer, detect, validate, uninstall |
| **raiz** | sourceUri |

Lista completa no log A5/A4 (components[0] a components[3] + sourceUri).

---

## Hardware relevante ja presente na bancada

Esta maquina **nao e VM limpa** — util para Fase 1 (capturar dados reais), **nao** para A1 (instalacao do zero).

| Dispositivo | HardwareID / InstanceId | Classe | Nota |
|-------------|---------------------------|--------|------|
| **Scanmatik SM-2** | `USB\VID_20A2&PID_0001` | SCANMATIK | Candidato a `pnpDevices.hardwareId` |
| **Tactrix Openport 2.0** | `USB\VID_0403&PID_CC4D` | VehiclePassThru | Util quando preencher tactrix |
| **Guardant Code** (dongle) | `USB\VID_0A89&PID_0009` | GuardantDongles | Varias instancias — relacionado a grd/§12.1 |

**Problem 45** em dezenas de dispositivos no inventario: entradas PnP stale/desconectadas comuns em bancada movimentada. Nao indica falha do instalador nesta etapa.

---

## Erro do operador (nao afeta resultado dos testes)

Markdown da matriz de testes foi colado diretamente no PowerShell apos A4, gerando erro de parser (`EmptyPipeElement`). Os testes A4/A5 ja haviam concluido com sucesso antes disso.

Para registrar resultados, editar os arquivos `.md` no editor — nao colar tabelas markdown no terminal.

---

## Proximos passos (atualizado)

Ver [ROADMAP.md](ROADMAP.md) para sequencia completa.

1. **Fase 1 — levantamento** usando esta bancada (Scanmatik + Guardant ja conectados)
2. Preencher `manifest.json` componente a componente
3. Primeiro fluxo feliz (`exit 0`) apos manifesto valido
4. Configurar exclusao Avast antes de testar instalacao real
5. VM limpa separada para A1/A2 quando manifesto estiver estavel

---

## Reteste pos-Fase 1 (2026-08-31 17:21) — FALHOU (corrigido em seguida)

**Comandos:**

```powershell
.\installer.ps1 -Interface scanmatik -PackageDir .\packages -DryRun
.\installer.ps1 -Interface scanmatik -PackageDir .\packages
```

| Comando | Exit | Problema |
|---------|:----:|----------|
| DryRun | **1** | Bug: `Test-Predicate` linha 738 — `minVersion` ausente em predicado `file` (scanmatik detect[1]) com `Set-StrictMode` |
| Instalacao | **12** | Validacao TODO varria manifesto inteiro (tactrix + sourceUri) em vez de so componentes scanmatik |

**Correcoes aplicadas:**

1. Acesso seguro a propriedades opcionais em predicados (`minVersion`, `expectedValue`, `state`, driver names)
2. `Get-SelectedManifestTodoFields` — TODOs so nos componentes da interface; `sourceUri` ignorado com `-PackageDir`
3. `grd.installer.silentArgs` preenchido (pendente validacao VM)

**Reteste 17:25 (ainda falhou):**

| Comando | Exit | Problema |
|---------|:----:|----------|
| DryRun | **1** | `TodoFields` e parametro Mandatory `[string[]]` — PowerShell 5.1 rejeita matriz vazia |
| Instalacao | **1** | StrictMode: `installPath` ausente no componente `grd` |

Correcoes adicionais: `[AllowEmptyCollection()]` em `TodoFields`; helper `Get-ObjectProperty` para campos opcionais do manifesto.

**Reteste 2026-09-01 10:00 — PASS**

| Comando | Exit | Resultado |
|---------|:----:|-----------|
| Instalacao (`-PackageDir`) | **0** | SKIPPED grd, scanmatik, pcmflash; detect+validate OK; J2534 Scanmatik valido |

PnP Scanmatik listou instancias `Status=Unknown Problem=CM_PROB_PHANTOM` (nos fantasma USB). Com `optional: true` isso nao falha a instalacao.

Este teste cobre **idempotencia na bancada** (equivalente A2). Nao cobre A1 (instalacao do zero em VM limpa).

---

## Referencias

- Matriz: [MATRIZ-TESTES.md](MATRIZ-TESTES.md)
- Checklist Fase 1: [FASE1-CHECKLIST.md](../FASE1-CHECKLIST.md)
- Changelog: [CHANGELOG.md](CHANGELOG.md)
