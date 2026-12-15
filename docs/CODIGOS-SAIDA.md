# Codigos de saida — Instalador PCMflash

Referencia rapida para diagnostico em campo. Cada falha grava no log: codigo, componente, etapa, causa provavel e acao sugerida (portugues).

---

## Sucesso e pendencias

| Codigo | Significado | Acao |
|:------:|-------------|------|
| 0 | Sucesso | Nenhuma |
| 3010 | Sucesso, reinicio pendente | Reiniciar manualmente; validar PCMflash apos reboot |

---

## Pre-execucao

| Codigo | Significado | Causa provavel | Acao sugerida |
|:------:|-------------|----------------|---------------|
| 10 | Sem privilegio administrativo | Processo nao elevado | Executar como admin; aceitar UAC |
| 11 | Parametro invalido ou ausente | Conflito DryRun/Force/Rollback | Corrigir linha de comando |
| 12 | Manifesto invalido ou com TODO | Fase 1 incompleta | `-DryRun` para listar campos; preencher manifest |
| 13 | PowerShell insuficiente | Versao < 5.1 | Usar PowerShell 5.1 Desktop |
| 14 | Disco insuficiente | C: abaixo de `minFreeDiskBytes` | Liberar espaco |

---

## Download e integridade

| Codigo | Significado | Causa provavel | Acao sugerida |
|:------:|-------------|----------------|---------------|
| 20 | Falha de download | Rede, URI, firewall | Verificar SourceUri e conectividade |
| 21 | SHA-256 divergente | Pacote alterado ou hash errado | Re-baixar; atualizar sha256 no manifesto |

---

## Falha de instalacao (exit 30+n)

| Codigo | Componente |
|:------:|------------|
| 30 | grd (GrdDrivers) |
| 31 | tactrix (Openport 2.0) |
| 32 | scanmatik (SM-2) |
| 33 | pcmflash |

---

## Falha de validacao (exit 40+n)

| Codigo | Componente / situacao |
|:------:|----------------------|
| 40 | grd — validate falhou |
| 41 | tactrix ou scanmatik — validate falhou (OpenPort: NSIS `/S` pode sair 0 antes do J2534; o kit agora espera dpinst e revalida) |
| 42 | Dispositivo PnP Code 52 (assinatura recusada) |
| 43 | Dispositivo PnP Code 43 (hardware/driver) |
| 44 | Registro J2534 ausente ou orfao |
| 45 | pcmflash — validate falhou |

### Code 42 — contexto adicional no log

O instalador referencia automaticamente:

- Secure Boot ativo
- HVCI (integridade de memoria) ativo

Quando aplicavel ao inventario coletado.

---

## Atribuicao de bloqueio externo

| Codigo | Significado | Quando e atribuido |
|:------:|-------------|-------------------|
| 50 | Bloqueio por antivirus | AV terceiros detectado + falha install/download; ou falha ao criar exclusao Defender |
| 51 | Bloqueio por politica de dominio | `PartOfDomain = true` + falha install/download |

---

## Erro generico

| Codigo | Significado |
|:------:|-------------|
| 1 | Erro inesperado nao classificado (excecao no script) |

---

## Rollback

| Codigo | Significado |
|:------:|-------------|
| 0 | Rollback concluido sem falhas |
| 1 | Um ou mais componentes falharam na desinstalacao |

---

## Exemplos de leitura de log

```
[2026-08-26T17:10:03] [ERROR] [SETUP] Codigo de saida: 10 | Etapa: privilegio | ...
```

```
[2026-08-26T17:15:00] [ERROR] [MANIFEST] Codigo de saida: 12 | Etapa: manifesto | ...
[2026-08-26T17:15:00] [ERROR] [MANIFEST]   - components[0].sha256
```

```
[2026-08-26T18:00:00] [WARN] [scanmatik] Dispositivo com HardwareID 'USB\VID_xxxx' ausente - interface nao conectada
```

WARN de dispositivo ausente **nao** implica codigo de erro — execucao pode terminar em 0 (criterio A7).

---

## Referencia normativa

Tabela completa: PCMFlash-Escopo.md §9
