# Indice de documentacao — Instalador PCMflash

Este indice centraliza toda a documentacao do projeto para analise tecnica, auditoria e evolucao.

---

## Politica de documentacao

Toda **criacao** ou **alteracao** de codigo, configuracao ou processo neste repositorio deve ser acompanhada de documentacao atualizada.

### O que documentar

| Tipo de mudanca | Documento(s) a atualizar |
|-----------------|--------------------------|
| Novo parametro ou comportamento do instalador | `OPERACAO.md`, `IMPLEMENTACAO-vX.Y.md`, `CHANGELOG.md` |
| Campo novo ou alterado no manifesto | `MANIFESTO.md`, `manifest.schema.json`, `CHANGELOG.md` |
| Codigo de saida novo ou alterado | `CODIGOS-SAIDA.md`, `PCMFlash-Escopo.md` (se spec mudar) |
| Resultado de teste em VM | `MATRIZ-TESTES.md` |
| Levantamento de bancada (Fase 1) | `FASE1-CHECKLIST.md`, `manifest.json`, `CHANGELOG.md` |
| Mudanca arquitetural | `ARQUITETURA.md`, `IMPLEMENTACAO-vX.Y.md` |
| Release / versao | `CHANGELOG.md`, `README.md` (versao atual) |

### Convencoes

- Idioma: portugues brasileiro **sem acentuacao** em nomes de arquivo e codigo.
- Especificacao normativa: [PCMFlash-Escopo.md](../PCMFlash-Escopo.md) — alteracoes de requisito devem ser refletidas la primeiro ou em conjunto.
- Versoes de implementacao: `docs/IMPLEMENTACAO-vX.Y.md` (uma analise por entrega relevante).
- Nao registrar credenciais, tokens ou URIs autenticadas em nenhum documento.

---

## Mapa de documentos

### Especificacao e planejamento

| Documento | Proposito |
|-----------|-----------|
| [PCMFlash-Escopo.md](../PCMFlash-Escopo.md) | Especificacao tecnica completa (requisitos normativos) |
| [FASE1-CHECKLIST.md](../FASE1-CHECKLIST.md) | Procedimento de levantamento em VM para manifesto |

### Implementacao e arquitetura

| Documento | Proposito |
|-----------|-----------|
| [IMPLEMENTACAO-v0.1.md](IMPLEMENTACAO-v0.1.md) | Analise da Entrega 1 (esqueleto + DryRun) |
| [ARQUITETURA.md](ARQUITETURA.md) | Diagramas, modulos e fluxos do `installer.ps1` |
| [MANIFESTO.md](MANIFESTO.md) | Referencia do contrato `manifest.json` |
| [manifest.schema.json](../manifest.schema.json) | Esquema JSON para validacao estrutural |

### Operacao e suporte

| Documento | Proposito |
|-----------|-----------|
| [OPERACAO.md](OPERACAO.md) | Guia de uso, parametros, log, estado e rollback |
| [CODIGOS-SAIDA.md](CODIGOS-SAIDA.md) | Codigos de saida, causas e acoes sugeridas |

### Qualidade

| Documento | Proposito |
|-----------|-----------|
| [MATRIZ-TESTES.md](MATRIZ-TESTES.md) | Criterios de aceitacao A1–A12 e resultados |
| [CHANGELOG.md](CHANGELOG.md) | Historico cronologico de alteracoes |
| [SESSAO-TESTES-2026-08-31.md](SESSAO-TESTES-2026-08-31.md) | Relatorio de sessao A4/A5/A2 |
| [TESTE-A1-VM.md](TESTE-A1-VM.md) | Playbook A1 (VM limpa) e A3 nesta bancada |
| [ROADMAP.md](ROADMAP.md) | Proximos passos e prioridades |

### Entrada do repositorio

| Documento | Proposito |
|-----------|-----------|
| [README.md](../README.md) | Visao geral e links rapidos |

---

## Relacao spec → codigo → doc

```
PCMFlash-Escopo.md  (O QUE deve fazer)
        │
        ├── installer.ps1 + manifest.json  (COMO faz)
        │
        └── docs/*.md  (ANALISE: o que foi feito, como operar, como testar)
```

---

## Historico de versoes documentadas

| Versao doc | Arquivo | Data | Escopo |
|------------|---------|------|--------|
| v0.1 | IMPLEMENTACAO-v0.1.md | 2026-08-26 | Entrega 1 — esqueleto, DryRun, fluxo completo parametrizado |
