# Arquitetura — Instalador PCMflash

**Versao:** v0.1  
**Arquivo principal:** `installer.ps1`

---

## Visao geral

```mermaid
flowchart TB
    subgraph entrada [Entrada]
        CLI[Parametros CLI]
        MAN[manifest.json]
    end

    subgraph nucleo [installer.ps1]
        LOG[Logging / Transcript]
        INV[Inventario ambiente]
        VAL_MAN[Validacao manifesto]
        SEL[Selecao componentes]
        PRED[Motor predicados]
        INST[Instalacao]
        INT_VAL[Validacao integrada]
        STATE[state.json]
    end

    CLI --> LOG
    LOG --> INV
    INV --> VAL_MAN
    MAN --> VAL_MAN
    VAL_MAN --> SEL
    SEL --> PRED
    PRED --> INST
    INST --> STATE
    INST --> INT_VAL
```

---

## Fluxo de execucao

```mermaid
flowchart TD
    start[Inicio] --> admin{Admin?}
    admin -- Nao --> e10[exit 10]
    admin -- Sim --> params{Parametros OK?}
    params -- Nao --> e11[exit 11]
    params -- Sim --> inv[Inventario]
    inv --> manifest[Carregar manifesto]
    manifest --> dry{DryRun?}
    dry -- Sim --> report[Relatorio + TODOs]
    report --> e0a[exit 0]
    dry -- Nao --> todo{Campos TODO?}
    todo -- Sim --> e12[exit 12]
    todo -- Nao --> rollback{Rollback?}
    rollback -- Sim --> rev[Desinstalar state.json]
    rev --> eRb[exit 0 ou 1]
    rollback -- Nao --> av[Exclusoes AV]
    av --> dl[Download + SHA256]
    dl --> loop[Componentes ordenados]
    loop --> detect{detect?}
    detect -- Sim sem Force --> skip[SKIPPED + validate]
    detect -- Nao ou Force --> install[Instalar]
    install --> validate{validate?}
    validate -- Falha --> e40[exit 40+n]
    validate -- OK --> stateW[Gravar state.json]
    skip --> next{Proximo?}
    stateW --> next
    next -- Sim --> loop
    next -- Nao --> final[J2534 + PnP]
    final --> sumario[Sumario]
    sumario --> reboot{Reboot?}
    reboot -- Sim --> e3010[exit 3010]
    reboot -- Nao --> e0b[exit 0]
```

---

## Ordem de componentes

```mermaid
flowchart LR
    grd[grd order 1]
    scan[scanmatik order 2]
    tac[tactrix order 2]
    pcm[pcmflash order 3]

    grd --> scan
    grd --> tac
    scan --> pcm
    tac --> pcm
```

Selecao por `-Interface`:

| Interface | Componentes instalados |
|-----------|------------------------|
| `scanmatik` | grd, scanmatik, pcmflash |
| `tactrix` | grd, tactrix, pcmflash |
| `both` | grd, scanmatik, tactrix, pcmflash |

A condicionalidade vem exclusivamente de `requiredFor` no manifesto — nunca de `if` hardcoded no script (Escopo §12.1).

---

## Motor de predicados

| Tipo | Verifica | Campos no manifesto |
|------|----------|---------------------|
| `registry` | Chave/valor existe | `path`, `name`, `expectedValue` |
| `file` | Arquivo existe | `path`, `minVersion` |
| `service` | Servico existe | `name`, `state` |
| `driver` | Driver em pnputil | `originalName`, `providerName` |
| `j2534` | Registro PassThru + DLL | `vendor` |

Listas `detect` e `validate`: **todos** os predicados devem ser verdadeiros.

---

## Persistencia

| Caminho | Conteudo |
|---------|----------|
| `<LogPath>\pcmflash-setup_<timestamp>.log` | Transcript completo |
| `C:\ProgramData\OficinaBinaria\pcmflash-setup\state.json` | Componentes instalados pela ferramenta |
| `%TEMP%\pcmflash-setup-<timestamp>\` | Pacotes baixados e logs de instalador |

---

## Empacotamento (Fase 5)

```mermaid
flowchart LR
    PS1[installer.ps1] --> PS2EXE[build/build-exe.ps1]
    PS2EXE --> EXE[pcmflash-setup.exe]
```

Dependencia: modulo `ps2exe`. Assinatura de codigo documentada como pendente em CHANGELOG.

---

## Dependencias externas

| Dependencia | Uso |
|-------------|-----|
| PowerShell 5.1 Desktop | Runtime |
| Windows Admin | Privilegio obrigatorio |
| Internet | Download de pacotes (execucao normal) |
| pnputil.exe | Instalacao de drivers `.inf` |
| Microsoft Defender cmdlets | Exclusoes AV (opcional `-SkipAvExclusion`) |

Nenhuma dependencia de modulos PowerShell externos no runtime do instalador.
