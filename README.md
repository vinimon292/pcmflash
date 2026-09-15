# Instalador Automatizado PCMflash

Ferramenta para preparar estacoes Windows (clientes) com driver de licenca, interface J2534 e PCMflash, em ordem deterministica e com log diagnosticavel.

**Versao atual da implementacao:** v0.1 (Entrega 1 — esqueleto + DryRun)  
**Especificacao de referencia:** [PCMFlash-Escopo.md](PCMFlash-Escopo.md)

---

## Documentacao

| Documento | Conteudo |
|-----------|----------|
| [docs/INDICE-DOCUMENTACAO.md](docs/INDICE-DOCUMENTACAO.md) | Indice completo e politica de documentacao |
| [docs/IMPLEMENTACAO-v0.1.md](docs/IMPLEMENTACAO-v0.1.md) | Analise do que foi implementado (Entrega 1) |
| [docs/ARQUITETURA.md](docs/ARQUITETURA.md) | Fluxos, modulos internos e dependencias |
| [docs/OPERACAO.md](docs/OPERACAO.md) | Como executar, parametros, log e rollback |
| [docs/MANIFESTO.md](docs/MANIFESTO.md) | Contrato do `manifest.json` |
| [docs/CODIGOS-SAIDA.md](docs/CODIGOS-SAIDA.md) | Tabela de codigos de saida e diagnostico |
| [docs/MATRIZ-TESTES.md](docs/MATRIZ-TESTES.md) | Criterios A1–A12 e status de execucao |
| [FASE1-CHECKLIST.md](FASE1-CHECKLIST.md) | Levantamento em VM para preencher manifesto |
| [docs/CHANGELOG.md](docs/CHANGELOG.md) | Historico de versoes e alteracoes |
| [docs/SESSAO-TESTES-2026-08-31.md](docs/SESSAO-TESTES-2026-08-31.md) | Relatorio A4/A5 (maquina real) |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Proximos passos atualizados |

---

## Arquivos do projeto

| Arquivo | Funcao |
|---------|--------|
| `installer.ps1` | Script principal (PowerShell 5.1) |
| `manifest.json` | Pacotes, predicados e parametros de instalacao |
| `manifest.schema.json` | Esquema JSON para validacao estrutural |
| `build/build-exe.ps1` | Empacotamento em `.exe` (Fase 5) |

---

## Inicio rapido

Requisitos: Windows 10/11 x64, PowerShell 5.1, privilegio de administrador.

```powershell
# Sem -Interface: abre lista (Scanmatik / Tactrix / Ambos)
.\installer.ps1

# Diagnosticar sem alterar o sistema
.\installer.ps1 -Interface scanmatik -DryRun

# Reverter apenas o que a ferramenta instalou
.\installer.ps1 -Interface scanmatik -Rollback
```

Log padrao: `C:\ProgramData\OficinaBinaria\pcmflash-setup\pcmflash-setup_<timestamp>.log`

---

## Estado do projeto

| Fase (Escopo §14) | Status |
|-------------------|--------|
| 1 — Levantamento manifesto | **Parcial** — ver [FASE1-RESULTADOS.md](docs/FASE1-RESULTADOS.md) |
| 2 — Fluxo feliz | Implementado (aguarda manifesto valido) |
| 3 — Robustez (v0.5) | Implementado em codigo; testes pendentes |
| 4 — Matriz A1–A12 | Parcial (**A4, A5, A6** PASS — ver [SESSAO-TESTES-2026-08-31.md](docs/SESSAO-TESTES-2026-08-31.md)) |
| 5 — `.exe` assinado (v1.0) | Build + kit root prontos; assinatura pendente |

---

## Proximo passo

Concluir Fase 1 em VM limpa com Scanmatik SM-2 e preencher `manifest.json` conforme [FASE1-CHECKLIST.md](FASE1-CHECKLIST.md).
