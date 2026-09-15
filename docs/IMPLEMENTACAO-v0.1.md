# Implementacao v0.1 — Entrega 1 (Esqueleto + DryRun)

**Data:** 2026-08-26  
**Referencia:** PCMFlash-Escopo.md §14 Entrega 1  
**Interface prioritaria:** Scanmatik SM-2  
**Status do manifesto:** esqueleto com campos `TODO` (Fase 1 pendente)

---

## 1. Objetivo desta entrega

Entregar o instalador funcional em estrutura e logica, capaz de:

- Executar inventario de ambiente e gerar log diagnosticavel
- Operar em modo `-DryRun` sem alterar o sistema
- Bloquear execucao normal enquanto o manifesto contiver `TODO` (`exit 12`)
- Implementar fluxo completo de instalacao, validacao, estado e rollback (ativos apos manifesto valido)

---

## 2. Artefatos criados

| Arquivo | Descricao |
|---------|-----------|
| `installer.ps1` | Script unico PowerShell 5.1 (~1600 linhas, regioes internas) |
| `manifest.json` | 4 componentes: `grd`, `scanmatik`, `tactrix`, `pcmflash` |
| `manifest.schema.json` | Esquema JSON v1 |
| `build/build-exe.ps1` | Wrapper PS2EXE para Fase 5 |
| `FASE1-CHECKLIST.md` | Procedimento de levantamento em VM |
| `docs/*` | Documentacao de analise (este conjunto) |

---

## 3. Conformidade com o escopo

| Requisito (Escopo) | Status | Observacao |
|--------------------|--------|------------|
| PS 5.1, script unico + manifest | OK | Sem modulos externos |
| Ordem grd → interface → pcmflash | OK | Via `order` + `requiredFor` |
| `-Interface` obrigatorio | OK | `ValidateSet` + exit 11 para conflitos de modo |
| `-DryRun` lista TODOs, exit 0 | OK | |
| Execucao normal rejeita TODO, exit 12 | OK | |
| Inventario §7.1 | OK | |
| Predicados registry/file/service/driver/j2534 | OK | |
| Download + SHA-256 | OK | SHA ignorado se TODO (WARN) |
| Exclusoes Defender §7.3 | OK | AV terceiros: WARN apenas |
| Idempotencia SKIPPED + validate | OK | |
| state.json + rollback | OK | |
| Codigos de saida §9 | OK | Inclui 50/51 atribuicao |
| Valores de terceiros hardcoded | OK | Nenhum — tudo no manifesto |
| Empacotamento `.exe` | Pendente | Script build pronto |

---

## 4. Estrutura interna do `installer.ps1`

| Regiao | Funcoes principais |
|--------|-------------------|
| Constantes | Mapeamento exit 30–33 / 40–45 |
| Logging | `Write-SetupLog`, `Start/Stop-SetupLogging` (transcript) |
| Exit helpers | `Exit-Setup` com diagnostico PT-BR |
| Utilitarios | `Test-HasTodoValue`, `Get-ManifestTodoFields`, estado JSON |
| Inventario | `Get-EnvironmentInventory`, pre-condicoes PS/disco |
| Manifesto | Carga local/remota, selecao por `requiredFor` |
| Predicados | `Test-Predicate`, detect/validate por componente |
| Download | `Get-PackagePath`, `Test-PackageIntegrity` |
| Antivirus | `Add-AntivirusExclusions` |
| Instalacao | `Invoke-ComponentInstaller`, suporte `pnputil` para `.inf` |
| Validacao integrada | J2534 §8.3, PnP §8.4 (Code 52/43) |
| Rollback | `Invoke-Rollback`, ordem inversa por `order` |
| Fluxo principal | `Invoke-InstallFlow`, ponto de entrada |

---

## 5. Comportamento por modo (estado atual)

### `-DryRun`

1. Verifica admin, parametros, inventario
2. Carrega manifesto
3. Lista componentes que seriam instalados
4. Lista todos os campos `TODO`
5. Executa `detect` pre-execucao (se predicados configurados)
6. **Nao altera o sistema** → `exit 0`

### Execucao normal (manifesto com TODO)

1. Mesmo inicio ate validacao de TODO
2. Nomeia cada campo faltante no log
3. `exit 12`

### Execucao normal (manifesto valido — pos-Fase 1)

1. Exclusoes AV → download → SHA-256
2. Loop ordenado: detect → install ou SKIPPED → validate → state
3. Validacao integrada J2534 + PnP
4. `exit 0` ou `3010` se reboot pendente

### `-Rollback`

1. Le `C:\ProgramData\OficinaBinaria\pcmflash-setup\state.json`
2. Desinstala em ordem inversa apenas `installedByTool: true`
3. Falha parcial nao interrompe demais componentes

---

## 6. Decisoes de implementacao

| Decisao | Motivo |
|---------|--------|
| `requiredFor` no manifesto para `grd` | Escopo §12.1 — nao hardcodar condicionalidade |
| `Exit-Setup` chama `exit` direto | Garantir codigo de saida correto (PS 5.1) |
| Log via transcript + Write-Host | Evitar lock de arquivo duplo |
| `ManifestPath` resolvido pos-param | `$PSScriptRoot` vazio com `-File` em alguns contextos |
| Atribuicao 50/51 | Dominio ou AV terceiros + falha em install/download |
| `manifest.schema.json` | Documentar contrato e permitir validacao futura |

---

## 7. Lacunas conhecidas (nao resolvidas nesta entrega)

Conforme Escopo §12 — preenchimento em bancada:

- Argumentos silenciosos reais de cada instalador
- Predicados `detect` / `validate` confirmados
- Vendor J2534 exato (Scanmatik / Tactrix)
- HardwareID dos dispositivos
- Metodos de desinstalacao
- SHA-256 dos pacotes
- SourceUri definitivo
- Confirmacao se `grd` e dongle PCMflash ou Scanmatik (§12.1)

---

## 8. Testes executados na implementacao

| Teste | Resultado | Evidencia |
|-------|-----------|-----------|
| A6 — sem admin | PASS | `exit 10`, log em `%TEMP%` se ProgramData indisponivel |
| A4 — TODO execucao normal | Nao executado | Requer admin (checagem antes do manifesto) |
| A5 — DryRun | Nao executado | Requer admin |
| Parser PS 5.1 | PASS | Script carrega sem erro de sintaxe |
| manifest.json | PASS | JSON valido, 4 componentes |

Ver matriz completa: [MATRIZ-TESTES.md](MATRIZ-TESTES.md)

---

## 9. Proxima entrega (v0.2 / Fase 2)

1. Preencher `manifest.json` via [FASE1-CHECKLIST.md](../FASE1-CHECKLIST.md)
2. Executar A1, A7, A10 em VM Scanmatik
3. Atualizar `IMPLEMENTACAO-v0.2.md` e `MATRIZ-TESTES.md` com resultados
4. Registrar hashes e URIs em `CHANGELOG.md`
