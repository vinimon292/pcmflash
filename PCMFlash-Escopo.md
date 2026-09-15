---
projeto: Instalador Automatizado PCMflash
tipo: especificacao-tecnica
destino: implementacao-assistida-por-IA
status: rascunho
versao: 0.2
data: 2026-08-26
tags:
  - projeto/instalador-pcmflash
  - windows/deployment
---

# Instalador Automatizado PCMflash — Especificação Técnica

## 0. Instruções ao implementador

Leia esta seção antes de escrever código.

1. **Não invente valores.** Parâmetros de instalação silenciosa, chaves de registro e nomes de arquivo dos instaladores de terceiros **não estão confirmados**. Tudo que não está confirmado está listado no §12 e deve vir de arquivo de configuração externo (`manifest.json`), nunca hardcoded nem deduzido.
2. **Onde faltar informação, gere código parametrizado e um `TODO` explícito.** Não preencha lacuna com valor plausível.
3. **Stack fixada:** PowerShell 5.1 (piso — não usar recursos exclusivos de PS 7+), script único + `manifest.json`, empacotamento em `.exe` apenas na fase final. Não propor outra stack.
4. **Toda operação que altera o sistema deve ser precedida de verificação e seguida de validação.** Instalar sem conferir resultado é falha de implementação, não de ambiente.
5. **Idempotência é requisito, não otimização.** Segunda execução em máquina já preparada termina em `exit 0` sem reinstalar nada.

---

## 1. Objetivo

Executável que prepara uma estação Windows do cliente para operar o PCMflash: instala o driver do dongle de licença, o driver da interface J2534 selecionada, o aplicativo da interface e o PCMflash — em ordem determinística, sem interação além do UAC, validando o resultado e produzindo log diagnosticável.

**Não faz parte do software:** licenciamento do PCMflash, configuração de rede/AnyDesk, instalação de outras ferramentas de bancada (IOTerminal, DPS, XGecu, ICOM A2), suporte a SO não-Windows, reparo de hardware.

---

## 2. Ambiente alvo

| Item | Valor |
|------|-------|
| SO | Windows 10 22H2 e Windows 11 (23H2, 24H2), x64 |
| Shell | PowerShell 5.1 (Desktop) |
| Privilégio | Administrador obrigatório |
| Rede | Internet disponível durante a execução |
| Interação | Somente aceite do UAC |

**Restrições:**
- Drivers sem assinatura WHQL podem ser recusados no Windows 11 com Secure Boot e/ou integridade de memória (HVCI) ativos.
- Antivírus pode bloquear ou colocar em quarentena instaladores e binários.
- Políticas de domínio podem impedir instalação de driver — deve ser **detectado e reportado**, não contornado.
- Nenhuma credencial da oficina pode ser solicitada, digitada ou persistida na máquina do cliente.

---

## 3. Componentes gerenciados

Ordem de instalação é obrigatória e nesta sequência:

| Ordem | ID | Componente | Função | Condição |
|:-----:|----|------------|--------|----------|
| 1 | `grd` | GrdDrivers | Driver do dongle de proteção (Guardant) que libera a licença | Sempre — ver §12.1 |
| 2 | `tactrix` | Openport2 setup | Driver + camada J2534 da Tactrix Openport 2.0 | Se interface = `tactrix` ou `both` |
| 2 | `scanmatik` | Scanmatik setup | Driver + aplicativo da interface Scanmatik SM-2 | Se interface = `scanmatik` ou `both` |
| 3 | `pcmflash` | PCMflash | Aplicação de leitura/gravação de ECU e TCU | Sempre |

Regras de ordem que não podem ser violadas:
- `grd` antes de `pcmflash` — caso contrário o PCMflash sobe sem licença.
- Driver de interface antes de `pcmflash` — o registro J2534 é lido na inicialização da aplicação.
- `tactrix` e `scanmatik` são independentes entre si; com `both`, qualquer ordem relativa serve.

---

## 4. Interface de linha de comando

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

| Parâmetro | Obrigatório | Default | Semântica |
|-----------|:-----------:|---------|-----------|
| `-Interface` | Sim | — | Ausente em modo não interativo → `exit 11` |
| `-ManifestPath` | Não | `.\manifest.json` | Manifesto local; se ausente, baixar de `SourceUri` |
| `-SourceUri` | Não | valor do manifesto | Origem base dos pacotes |
| `-LogPath` | Não | `C:\ProgramData\OficinaBinaria\pcmflash-setup\` | Diretório de log |
| `-Force` | Não | `false` | Reinstala componentes já presentes |
| `-DryRun` | Não | `false` | Coleta diagnóstico e valida o manifesto; **não altera nada** |
| `-Rollback` | Não | `false` | Desinstala apenas o que a ferramenta instalou |
| `-SkipAvExclusion` | Não | `false` | Não mexe no Defender (ambiente gerenciado) |

`-DryRun` e `-Rollback` são mutuamente exclusivos com execução normal.

---

## 5. Manifesto (`manifest.json`)

Contrato entre a ferramenta e os pacotes. **Toda informação volátil de terceiros mora aqui.**

```json
{
  "schemaVersion": 1,
  "packageVersion": "2026.08",
  "sourceUri": "https://<origem-definida>/pcmflash/2026.08/",
  "components": [
    {
      "id": "grd",
      "displayName": "GrdDrivers",
      "file": "GrdDrivers.exe",
      "sha256": "TODO",
      "order": 1,
      "requiredFor": ["tactrix", "scanmatik", "both"],
      "installer": {
        "kind": "TODO: inno|nsis|msi|installshield|unknown",
        "silentArgs": ["TODO"],
        "successExitCodes": [0],
        "rebootExitCodes": [3010]
      },
      "detect": [
        { "type": "TODO: registry|file|service|driver", "path": "TODO" }
      ],
      "validate": [
        { "type": "TODO", "path": "TODO" }
      ],
      "uninstall": { "kind": "TODO", "args": ["TODO"] }
    }
  ]
}
```

Regras:
- Campo com valor `"TODO"` faz o manifesto ser rejeitado em execução normal (`exit 12`), mas **aceito em `-DryRun`**, que deve listar exatamente quais campos faltam.
- `detect` decide se o componente já está instalado. `validate` decide se a instalação teve êxito. São listas de predicados; todos devem ser verdadeiros.
- Tipos de predicado suportados: `registry` (chave/valor existe, opcionalmente comparando valor), `file` (arquivo existe, opcionalmente versão mínima), `service` (serviço existe e estado), `driver` (driver publicado em `pnputil /enum-drivers`), `j2534` (ver §8.3).
- `installer.kind = "unknown"` → executar com os `silentArgs` fornecidos e tratar como caixa-preta, validando só por `validate`.

---

## 6. Fluxo de execução

```
1.  Iniciar transcript de log
2.  Verificar privilégio administrativo            → falha: exit 10
3.  Validar parâmetros                             → falha: exit 11
4.  Coletar inventário de ambiente (§7)            → registrar em log
5.  Carregar e validar manifesto                   → falha: exit 12
6.  Se -DryRun: emitir relatório de ambiente + lacunas do manifesto → exit 0
7.  Se -Rollback: executar §11.2 → exit conforme resultado
8.  Aplicar exclusões de antivírus (§7.3)          → falha não fatal, registrar
9.  Baixar pacotes ausentes                        → falha: exit 20
10. Verificar SHA-256 de cada arquivo              → falha: exit 21
11. Selecionar componentes conforme -Interface
12. Para cada componente, em ordem:
      a. Avaliar predicados 'detect'
      b. Se instalado e não -Force: marcar SKIPPED, seguir
      c. Executar instalador com silentArgs, capturar exit code e stdout/stderr
      d. Exit code fora de successExitCodes/rebootExitCodes → exit 30+n
      e. Avaliar predicados 'validate' → falha: exit 40+n
      f. Registrar estado no arquivo de estado (§11.1)
13. Validação final integrada (§8.3, §8.4)         → falha: exit 4x
14. Emitir sumário no log
15. Se algum componente pediu reboot: exit 3010 (não reiniciar automaticamente)
16. exit 0
```

```mermaid
flowchart TD
    A[Início] --> B{Admin?}
    B -- N --> Z1[exit 10]
    B -- S --> C[Inventário de ambiente]
    C --> D[Manifesto]
    D --> E{DryRun?}
    E -- S --> R[Relatório + exit 0]
    E -- N --> F[Exclusões AV]
    F --> G[Download + SHA-256]
    G --> H[grd]
    H --> I[Driver de interface]
    I --> J[pcmflash]
    J --> K[Validação integrada]
    K -- OK --> L[exit 0]
    K -- Falha --> M[exit 4x + log]
```

---

## 7. Inventário e preparação de ambiente

### 7.1 Coleta obrigatória (sempre logada)

| Dado | Fonte |
|------|-------|
| Versão, build e edição do Windows | `Get-CimInstance Win32_OperatingSystem`, `[Environment]::OSVersion` |
| Arquitetura | `$env:PROCESSOR_ARCHITECTURE` |
| Versão do PowerShell | `$PSVersionTable` |
| Estado do Secure Boot | `Confirm-SecureBootUEFI` (envolver em try/catch — lança em BIOS legado) |
| Integridade de memória (HVCI) | `HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity` → `Enabled` |
| Test signing | `bcdedit /enum {current}` → `testsigning` |
| Antivírus registrados | `Get-CimInstance -Namespace root\SecurityCenter2 -ClassName AntiVirusProduct` |
| Máquina em domínio | `Get-CimInstance Win32_ComputerSystem` → `PartOfDomain` |
| Espaço livre em disco | `Get-PSDrive C` |
| Instalações preexistentes dos 4 componentes | predicados `detect` do manifesto |
| Dispositivos com problema | `Get-PnpDevice | Where-Object Status -ne 'OK'` |

### 7.2 Pré-condições que abortam

- Sem privilégio administrativo → `exit 10`
- PowerShell < 5.1 → `exit 13`
- Espaço livre insuficiente (limite do manifesto) → `exit 14`

### 7.3 Antivírus

- Defender: `Add-MpPreference -ExclusionPath` para o diretório temporário de download **e** os diretórios de instalação — **antes** do download.
- AV de terceiros detectado em `root\SecurityCenter2`: não tentar manipular. Registrar nome do produto e emitir aviso no log e no console indicando exclusão manual.
- Falha na criação de exclusão **não** aborta; é registrada e considerada na atribuição de causa provável se houver falha posterior.
- Com `-SkipAvExclusion`, esta seção é inteiramente ignorada.

---

## 8. Instalação e validação

### 8.1 Execução de instalador

- `Start-Process -FilePath <exe> -ArgumentList <silentArgs> -Wait -PassThru`; usar `.ExitCode` do objeto retornado.
- Timeout por componente definido no manifesto (default 600 s). Estouro → tratar como falha do componente.
- Redirecionar stdout/stderr para arquivo e anexar ao log.
- Nunca suprimir código de saída.

### 8.2 Drivers

Quando o pacote expõe `.inf`, preferir:
```
pnputil /add-driver <arquivo.inf> /install /subdirs
```
Verificação correspondente: `pnputil /enum-drivers` filtrando por `OriginalName` / `ProviderName`. É determinístico, ao contrário de inferir sucesso do exit code do instalador de terceiro.

### 8.3 Validação J2534 (predicado `j2534`)

Interfaces compatíveis registram-se sob:
```
HKLM\SOFTWARE\WOW6432Node\PassThruSupport.04.04\<Vendor>
```
O predicado é verdadeiro quando:
1. Existe subchave para o vendor esperado (`Tactrix` / `Scanmatik` — nome exato em `manifest.json`, ver §12.2); **e**
2. O valor `FunctionLibrary` dessa subchave aponta para um `.dll` que existe em disco.

Conferir apenas a existência da chave é insuficiente — desinstalações parciais deixam chave órfã apontando para DLL ausente.

### 8.4 Validação de dispositivo

`Get-PnpDevice` filtrando os `InstanceId`/`HardwareID` do manifesto. Distinguir explicitamente no log e na mensagem final:

| Situação | Interpretação | Ação |
|----------|---------------|------|
| Driver publicado, dispositivo ausente | Interface não conectada | Aviso, não erro — a instalação está correta |
| Dispositivo presente, `Status = Error`, Code 52 | Assinatura de driver recusada | `exit 42`, apontar Secure Boot/HVCI no diagnóstico |
| Dispositivo presente, Code 43 | Falha de hardware ou driver | `exit 43` |
| Driver não publicado | Instalação de driver falhou | `exit 4x` do componente |

Essa distinção é obrigatória: hardware não conectado não pode ser reportado como falha de instalação.

---

## 9. Códigos de saída

| Código | Significado |
|:------:|-------------|
| 0 | Sucesso |
| 10 | Sem privilégio administrativo |
| 11 | Parâmetro obrigatório ausente ou inválido |
| 12 | Manifesto inválido, ilegível ou com campos `TODO` |
| 13 | Versão de PowerShell insuficiente |
| 14 | Espaço em disco insuficiente |
| 20 | Falha de download |
| 21 | SHA-256 divergente |
| 30 | Falha de instalação — `grd` |
| 31 | Falha de instalação — `tactrix` |
| 32 | Falha de instalação — `scanmatik` |
| 33 | Falha de instalação — `pcmflash` |
| 40 | Falha de validação — `grd` |
| 41 | Falha de validação — driver de interface |
| 42 | Dispositivo com Code 52 (assinatura) |
| 43 | Dispositivo com Code 43 |
| 44 | Registro J2534 ausente ou órfão |
| 45 | Falha de validação — `pcmflash` |
| 50 | Bloqueio atribuído a antivírus |
| 51 | Bloqueio atribuído a política de domínio |
| 3010 | Sucesso, reinício pendente |

Todo caminho de erro grava, antes de sair: código, componente, etapa, causa provável e ação sugerida em português.

---

## 10. Log

- Caminho: `<LogPath>\pcmflash-setup_<yyyyMMdd-HHmmss>.log`
- `Start-Transcript` no início, `Stop-Transcript` em bloco `finally`.
- Linha: `[ISO-8601] [NÍVEL] [COMPONENTE] mensagem` — níveis `INFO`, `WARN`, `ERROR`.
- Conteúdo mínimo: inventário do §7.1, versão do manifesto, decisão `detect` por componente, comando executado, exit code, resultado de cada predicado `validate`, sumário final.
- **Não** registrar credenciais, tokens nem URIs autenticadas.

---

## 11. Estado, idempotência e reversão

### 11.1 Arquivo de estado

`C:\ProgramData\OficinaBinaria\pcmflash-setup\state.json`

Registra, por componente: `id`, `packageVersion`, timestamp, `installedByTool` (bool), método de desinstalação resolvido. É a fonte de verdade do rollback — só é revertido o que tem `installedByTool = true`.

### 11.2 Reversão

Percorre `state.json` em ordem inversa de instalação, aplicando `uninstall` do manifesto. Componente com `installedByTool = false` é preservado e registrado como ignorado. Falha de desinstalação de um componente não interrompe os demais; o código de saída reflete o conjunto.

### 11.3 Idempotência

Sem `-Force`, componente cujos predicados `detect` são verdadeiros é marcado `SKIPPED` e a validação `validate` ainda é executada. Segunda execução em máquina íntegra: `exit 0`, nenhuma alteração de sistema, log contendo apenas `SKIPPED` e `validate` bem-sucedidos.

---

## 12. Lacunas conhecidas

Não implementar por suposição. Preencher no `manifest.json` após levantamento em bancada.

### 12.1 Atribuição do GrdDrivers — impacta a lógica de seleção

O material de origem descreve o `GrdDrivers` como driver do dongle do Scanmatik. Guardant é o esquema de proteção de licença usado pelo próprio PCMflash, não pela interface Scanmatik. Teste: remover o dongle e verificar o que deixa de funcionar — a interface ou a liberação de módulos do PCMflash.

- Se for licença do PCMflash → `grd` é **sempre obrigatório**, independente de `-Interface` (como está nesta spec).
- Se for driver do Scanmatik → `grd` passa a ser condicional a `scanmatik`/`both`, e `requiredFor` no manifesto muda.

Até a confirmação, implementar como sempre obrigatório e manter a condicionalidade expressa em `requiredFor`, nunca em `if` no código.

### 12.2 Demais lacunas

| # | Lacuna | Como resolver |
|---|--------|---------------|
| 1 | Empacotador e argumentos silenciosos reais de cada um dos 4 instaladores | Inspecionar cada `.exe` (strings, recursos, `/?`, `/help`) e validar em VM limpa |
| 2 | Predicados `detect` e `validate` de cada componente | Snapshot de registro/arquivos/serviços antes e depois da instalação em VM limpa |
| 3 | Nome exato do vendor sob `PassThruSupport.04.04` para Tactrix e Scanmatik | Ler a chave em máquina com cada interface instalada |
| 4 | `HardwareID` / `InstanceId` dos dispositivos | `Get-PnpDevice` com cada interface conectada |
| 5 | Método de desinstalação de cada componente | `HKLM\...\Uninstall` após instalação |
| 6 | Origem de distribuição definitiva | Deve dispensar autenticação; requisito, não preferência (§2) |
| 7 | Permissão de redistribuição do pacote | Verificar termos de licença dos componentes de terceiros |
| 8 | Procedimento de assinatura para drivers não assinados no Windows 11 | Reaproveitar o já validado no laboratório (certificado próprio, `inf2cat`, `signtool`) — decidir se entra no escopo do instalador ou fica como procedimento manual |

Itens 1 a 5 são pré-requisito da Fase 2 — sem eles não há como escrever `manifest.json` válido.

---

## 13. Critérios de aceitação

Cada item é um teste executável, não uma opinião.

| # | Teste | Resultado esperado |
|---|-------|--------------------|
| A1 | VM limpa (Win10 22H2 e Win11 24H2), interface conectada, execução única | `exit 0`; PCMflash comunica com a interface |
| A2 | Repetir A1 na mesma máquina, sem `-Force` | `exit 0`; nenhum instalador executado; log só com `SKIPPED` |
| A3 | Corromper 1 byte de um pacote baixado | `exit 21` antes de qualquer instalação |
| A4 | Manifesto com campo `TODO` em execução normal | `exit 12`, campo faltante nomeado |
| A5 | Idem em `-DryRun` | `exit 0`, relatório listando todas as lacunas |
| A6 | Executar sem elevação | `exit 10`, nenhuma alteração no sistema |
| A7 | Instalação completa sem interface conectada | `exit 0` com `WARN` de dispositivo ausente — não erro |
| A8 | Win11 com Secure Boot + HVCI e driver não assinado | `exit 42` com diagnóstico apontando assinatura |
| A9 | `-Rollback` após A1 | Componentes com `installedByTool = true` removidos; demais preservados |
| A10 | Instalação parcial preexistente (só `grd`) | Completa os faltantes, `SKIPPED` em `grd`, `exit 0` |
| A11 | Grep no log de qualquer execução | Nenhuma credencial, token ou URI autenticada |
| A12 | Interface `both` em máquina com as duas | Ambos os registros J2534 válidos com DLL existente |

---

## 14. Fases

| Fase | Escopo | Saída |
|------|--------|-------|
| 1 | Levantamento das lacunas §12.1 e §12.2 (itens 1–5) em VM limpa | `manifest.json` preenchido |
| 2 | Fluxo feliz: download, verificação, instalação ordenada, `validate` | v0.1 |
| 3 | Erros, códigos de saída, log, `state.json`, idempotência, rollback | v0.5 |
| 4 | Execução dos testes A1–A12 e correções | Matriz preenchida |
| 5 | Assinatura de código, documentação de erros, procedimento de atualização | v1.0 |

---

## 15. Documentacao de implementacao

A especificacao deste arquivo define **requisitos**. A documentacao de **implementacao e analise** vive no repositorio:

| Documento | Conteudo |
|-----------|----------|
| [README.md](README.md) | Visao geral e inicio rapido |
| [docs/INDICE-DOCUMENTACAO.md](docs/INDICE-DOCUMENTACAO.md) | Indice completo e politica de documentacao |
| [docs/IMPLEMENTACAO-v0.1.md](docs/IMPLEMENTACAO-v0.1.md) | Analise da Entrega 1 (codigo entregue) |
| [docs/ARQUITETURA.md](docs/ARQUITETURA.md) | Fluxos e modulos do instalador |
| [docs/OPERACAO.md](docs/OPERACAO.md) | Parametros, log, rollback |
| [docs/MANIFESTO.md](docs/MANIFESTO.md) | Contrato do manifest.json |
| [docs/CODIGOS-SAIDA.md](docs/CODIGOS-SAIDA.md) | Codigos de saida e diagnostico |
| [docs/MATRIZ-TESTES.md](docs/MATRIZ-TESTES.md) | Criterios A1–A12 e status |
| [docs/CHANGELOG.md](docs/CHANGELOG.md) | Historico de alteracoes |
| [FASE1-CHECKLIST.md](FASE1-CHECKLIST.md) | Levantamento em VM (Fase 1) |

**Regra:** toda alteracao de codigo ou configuracao deve atualizar a documentacao correspondente (ver politica em INDICE-DOCUMENTACAO.md).
