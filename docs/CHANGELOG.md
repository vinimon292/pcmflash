# Changelog — Instalador PCMflash

Formato baseado em [Keep a Changelog](https://keepachangelog.com/).  
Versoes seguem entregas do Escopo §14.

---

## [Nao lancado]

### Corrigido (2026-11-30 — Tactrix stub Synaptics / exit 41)

- O `openport2_setup_1024820.exe` do kit era um stub "Synaptics Pointing Device Driver" que ignora `/S` e sai 0 em <1s sem copiar DLL nem J2534
- O kit agora leva o NSIS interno da Tactrix (1.02.0.4820, SHA `a7ec421c...`); stub antigo ainda e aceito via `alternateSha256` e extraido em TEMP
- `/D=` foi removido do NSIS (INSTDIR padrao do vendor)
- NSIS e copiado para TEMP (OneDrive/Avast nao travam o exe)
- Fallback grava `op20pt32.dll` em SysWOW64, chave `PassThruSupport.04.04` e `pnputil` do payload `packages/openport2` mesmo sem USB

### Corrigido (2026-10-15 — Tactrix validate exit 41)

- NSIS `/S` do OpenPort podia sair 0 antes do dpinst/J2534; o setup agora espera filhos (`dpinst`/`openport`) e revalida com retry
- Predicado `j2534` aceita FunctionLibrary em SysWOW64/System32 (WOW64) e vendor Tactrix com nome proximo
- `openport2.inf` no validate do tactrix e opcional: sem USB o dpinst pode nao publicar o INF e isso nao e mais exit 41
- Arquivo `op20pt32.dll` tambem e procurado em System32 e na pasta OpenECU
- NSIS recebe `/D=` por ultimo (caminho 8.3), igual ao Inno `/DIR=`

### Adicionado (2026-10-01 — Scanmatik 2.21.22 como opcao)

- Pacote `Scanmatik_2.21.22_Setup.exe` (SHA `1b9ef21b...`) no manifesto, AppId `Scanmatik_is1`
- Lista do setup: Scanmatik 2.21.21, Scanmatik 2.21.22 (interfaces desatualizadas), Tactrix, Ambos 2.21.21 e Ambos 2.21.22
- Detect do 2.21.22 usa `DisplayVersion=2.21.22` na chave Uninstall; 2.21.21 instalado nao faz SKIPPED dessa opcao

### Corrigido (2026-09-23 — coexistencia PCMflash 1.2.0 + original)

- O 1.2.0 instala em `C:\Program Files (x86)\PCMflash120`, nao em `PCMflash`
- Detect/validate deixam de aceitar o PCMflash original 1.4.x como se fosse o 1.2.0
- Inno do 1.2.0 nao desinstala nem sobrescreve o original (AppId/App Paths ocultos durante o setup)
- Atalho `PCMflash 1.2.0` com WorkingDirectory na pasta isolada; `/NOICONS` evita trocar o atalho original
- Rollback remove so a pasta 120
- Hosts com loopback em pcmflash.ru e comentado para o dialogo de update aparecer (clicar Nao)
- Inno 1.2.0 ignora `/NOICONS` e recria o AppId `{98E986CB-...}`: o setup agora compara caminho 8.3 (`PROGRA~2`), move a chave do 1.2.0 para `PCMflash120_is1` e devolve atalho `PCMflash.lnk` ao original

### Alterado (2026-09-11 — PCMflash 1.2.0 + lista de interface)

- Pacote `pcmflash-1.2.0.exe` (SHA `fcd91052...`, Inno 5.5.7, mesmos silent args). `minVersion` 1.2.0.0
- `tactrix.uninstall` preenchido: `OpenECU\OpenPort 2.0\uninstall.exe /S` (NSIS, mesmo `/S` do setup)
- Sem `-Interface`, abre lista WinForms: Scanmatik / Tactrix / Ambos
- `preparar-kit-vm.ps1` copia so os `.exe` do manifesto

### Adicionado (2026-09-10 — assinatura oficina)

- `build-exe.ps1` assina `pcmflash-setup.exe` com certificado `CN=Oficina Binaria` (store do usuario)
- `scripts\confiar-certificado-oficina.ps1` importa o `.cer` em TrustedPublisher/Root e faz Unblock-File
- O instalador tambem importa o `.cer` do kit quando roda como admin
- Chave privada nao entra no repositorio (so o `.cer` publico)

### Validado (2026-09-10 — Fase 5 exe no cliente)

- `C:\pcmflash-kit\pcmflash-setup.exe -Interface scanmatik` no PC `supor`: PackageDir padrao, SKIPPED x3, validate OK, WARN USB (A7), exit 0
- Exe 107520 bytes (10/09/2026 14:15)

### Validado (2026-09-10 — Fase 5 DryRun exe)

- `pcmflash-setup.exe -Interface scanmatik -DryRun` na oficina: exit 0, detect INSTALADO x3, 0 TODO ativo (sourceUri ignorado pelo PackageDir padrao)

### Adicionado (2026-09-10 — Fase 5 kit exe)

- `Get-SetupKitRoot`: acha `manifest.json` e `packages\` ao lado do `.exe` (PS2EXE deixa `$PSScriptRoot` vazio; admin abre em `system32`)
- Sem `-PackageDir`, usa `<kit>\packages` se existir (evita exit 12 do `sourceUri` TODO)
- `build\build-exe.ps1` instala `ps2exe` se faltar, pede UAC (`requireAdmin`) e grava `pcmflash-setup.exe`
- `preparar-kit-vm.ps1` copia o `.exe` quando existir

### Validado (2026-09-10 — A11 logs)

- 24 logs em `C:\ProgramData\OficinaBinaria\pcmflash-setup` (02/09 a 10/09): nenhum match de password/token/bearer/apikey/secret/URI `user:pass@`

### Validado (2026-09-10 — A10 + reinstall)

- PC `supor`: grd SKIPPED, scanmatik INSTALLED, pcmflash INSTALLED, exit 0
- Inno usou `/DIR=C:\PROGRA~2\Scanmatik`; J2534 `Scanmatik - SM2 USB` OK; WARN HardwareID (A7)

### Corrigido (2026-09-10 — Inno /DIR= 8.3)

- Mesmo sem residual, `/DIR=C:\Program Files (x86)\Scanmatik` ainda virava `C:\Program\`
- Agora o Inno recebe `/DIR=C:\PROGRA~2\Scanmatik` (sem espaco). O destino real continua sendo Program Files (x86)

### Corrigido (2026-09-10 — Inno residual reusa C:\Program\)

- Se `Scanmatik_is1` aponta para outra pasta, o Inno ignora `/DIR=` e reinstala no residual
- Antes do setup, o instalador roda `unins000.exe /SILENT` quando `InstallLocation` != `installPath`
- Nao toca em `sdbinst` / Clip Compat Layer (so `unins000.exe`)

### Corrigido (2026-09-10 — Inno /DIR= com espaco)

- `/DIR=C:\Program Files (x86)\...` sem aspas era cortado em `/DIR=C:\Program`
- Apos A9, o Scanmatik instalou em `C:\Program\`, validate do `smj2534.dll` falhou (exit 41)
- Args Inno agora vao com `/DIR="..."` e `/LOG="..."` via ProcessStartInfo (nao Start-Process ArgumentList)

### Validado (2026-09-10 — A9 rollback)

- PC `supor`: `-Rollback` removeu pcmflash, scanmatik e grd (ordem inversa), exit 0
- `state.json` tinha GUID da oficina; o resolver usou `C:\ProgramData\Package Cache\{5b96b46a-24c8-4570-b1db-4b0d66a220fd}\GrdDrivers.exe`

### Corrigido (2026-09-09 — uninstall Grd GUID por maquina)

- Rollback e `state.json` resolvem `GrdDrivers.exe` pelo registro (`QuietUninstallString`) ou por `Package Cache\*\GrdDrivers.exe`
- O GUID do manifesto (`{274b8b38-...}`) continua como fallback da oficina; no PC `supor` o caminho local e gravado na instalacao e reconsultado no `-Rollback`
- Uninstall EXE agora espera processo filho (mesmo padrao Burn/Inno da instalacao)

### Validado (2026-09-08 — A3 integridade)

- Copia temporaria de `GrdDrivers.exe` com 1 byte alterado: SHA-256 divergente, exit 21 na etapa integridade, sem chamar o setup
- Script `teste-a3-integridade.ps1`: A3 EXIT 21, script PASS 0. Pasta `packages\` original intacta

### Validado (2026-09-08 — silent GrdDrivers)

- Apos uninstall pela UI, `GrdDrivers.exe /quiet /norestart` (sem `/install`, sem Hidden, exe no PackageDir): **INSTALLED**, exit 0
- GUID do Package Cache e por maquina (`{5b96b46a-...}` neste PC; o do manifesto e da oficina)

### Validado (2026-09-08 — silent Scanmatik)

- Inno 5.6.1 copiou arquivos, gravou `PassThruSupport.04.04\Scanmatik - SM2 USB` e `Installation process succeeded`
- O exe pai sai em <1s; o filho `._cache_Scanmatik_*.exe` (`/SL5=`) e quem instala

### Corrigido (2026-09-08 — stub Inno /SL5)

- `Wait-RelatedInstallerProcesses` tambem espera `._cache_` e `/SL5=`
- Inno usa `%TEMP%\pcmflash-setup-*` como WorkingDirectory (nao suja o PackageDir)

### Corrigido (2026-09-08 — Scanmatik Inno no-op)

- Inno recebe `/DIR=` do `installPath` (string no exe)
- Antes de rodar, lista chave Uninstall residual (Inno costuma sair 0 em <1s se o AppId ficou apos o unins)

### Validado (2026-09-08 — silent PCMflash)

- Inno com `/SP- /VERYSILENT` + sem Hidden + exe no PackageDir: **INSTALLED**, validate OK, exit 0
- Log vendor: `Installation process succeeded` (PC `supor`, 16:26)
- grd e scanmatik nesta rodada: SKIPPED (ja estavam no sistema)

### Corrigido (2026-09-08 — StrictMode Uninstall)

- `Write-PredicateFailureDetail` tipo `file` nao acessa `DisplayName`/`DisplayVersion` direto (chaves Uninstall sem essas propriedades; exit 1 no StrictMode)

### Corrigido (2026-09-08 — Defender no TEMP)

- Com `-PackageDir`, o setup roda do kit (nao copia para `%TEMP%`; o Defender quarentenava o exe no TEMP)
- Exclusao Defender tambem no diretorio do kit e no processo de cada `.exe` do manifesto

### Corrigido (2026-09-08 — silent Inno/Burn)

- `Start-Process` sem `WindowStyle Hidden` (Escopo §8.1; Hidden batia com no-op de 1–2 s)
- `grd.installer.kind = burn`; silent observado: `/quiet /norestart` (sem `/install`, que nao existe no exe)
- Scanmatik e PCMflash: `/SP-` antes de `/VERYSILENT` (string no Inno 5.5.7)
- Log nativo no TEMP: Inno `/LOG=`, Burn `/log:`

### Validado (2026-09-03 — A1 PC limpo, usuario supor)

- Exit 0; SKIPPED grd + scanmatik + pcmflash; J2534 `Scanmatik - SM2 USB` OK
- A7 no mesmo run: WARN `USB\VID_20A2&PID_0001` ausente
- Silent grd/scanmatik/pcmflash **nao instala do zero** neste PC; A1 fechou com UI + validate do installer
- Log: `C:\ProgramData\OficinaBinaria\pcmflash-setup\pcmflash-setup_20260903-172212.log`
- Validacao manual: PCMflash listou a interface Scanmatik

### Corrigido (2026-09-03 — A1 Inno silent no-op)

- Scanmatik e PCMflash: `/VERYSILENT` pode sair 0 em ~1s sem gravar J2534 nem `PCMflash.exe`
- Inno agora gera `/LOG` no TEMP; log curto avisa no-op; acao do exit 41/45 e por componente
- Predicado `file` lista Uninstall (PCMflash/Scanmatik/Grd) quando o arquivo nao aparece

### Corrigido (2026-09-03 — A1 grdusb.sys / Defender)

- `grdusb.sys` pode existir so no DriverStore ate o dongle USB; predicado `file` tambem procura la
- `Get-FileSha256` trata quarentena do Defender (exit 50) em vez de explodir no StrictMode
- Exclusao Defender inclui `-PackageDir`

### Corrigido (2026-09-03 — A1 validate grd exit 40)

- GrdDrivers `/install /quiet` pode sair 0 em ~2s sem publicar `grdusb.inf` (produto Burn ja registrado)
- `repairArgs`: `/repair /quiet /norestart` apos validate falhar
- Log extra de pnputil/arquivo quando predicado falha

### Corrigido (2026-09-02 — A1 no segundo PC)

- **GrdDrivers (WiX Burn) travava** `Start-Process -Wait` + redirecionamento de stdout/stderr
- Timeout de instalacao agora e aplicado (`WaitForExit`); se estourar e `validate` passar, segue
- Sem dongle Guardant o Gerenciador de dispositivos nao lista o driver — detect usa `pnputil`, nao a arvore PnP

### Corrigido (2026-08-31 — reteste bancada)

- **Bug StrictMode:** `Test-Predicate` tipo `file` falhava ao acessar `minVersion` ausente (DryRun exit 1)
- **Validacao TODO:** apenas componentes selecionados por `-Interface`; `sourceUri` ignorado quando `-PackageDir` valido
- **grd.installer.silentArgs:** preenchido com `/install /quiet /norestart` (espelho do uninstall; validar em VM)
- **PS 5.1:** `-TodoFields` rejeitava matriz vazia (`Mandatory` + `[string[]]`) — DryRun com 0 TODOs ativos
- **StrictMode:** `installPath`/`driverInf`/`pnpDevices` e outras propriedades opcionais agora via `Get-ObjectProperty`

### Planejado

- Validar silent args grd em VM (`/install /quiet /norestart`)
- Preencher tactrix uninstall e sourceUri
- Execucao A1/A3/A7–A12 (A1 em VM; A3 pode rodar nesta bancada)
- Empacotamento e assinatura de `pcmflash-setup.exe`

### Validado (2026-09-01 — bancada)

- Fluxo scanmatik + `-PackageDir`: exit 0, SKIPPED em grd, scanmatik, pcmflash
- Detect + validate OK nos 3 componentes; J2534 Scanmatik valido
- tactrix: `kind=nsis`, `silentArgs=["/S"]` (strings Nullsoft no exe; uninstall ainda TODO)
- Scripts: `scripts/teste-a3-integridade.ps1`, `scripts/preparar-kit-vm.ps1`
- Playbook A1: `docs/TESTE-A1-VM.md`

---

## [0.2.0] — 2026-08-31

### Fase 1 — levantamento bancada (parcial)

- `manifest.json` preenchido com dados reais da bancada (J2534, drivers, PnP, SHA-256, detect/validate/uninstall)
- Scripts: `scripts/fase1-levantamento.ps1`, `fase1-probe-installers.ps1`, `fase1-preparar-pacotes.ps1`
- Pasta `packages/` com instaladores copiados
- Parametro `-PackageDir` no instalador para testes sem sourceUri remoto
- Documentacao: `docs/FASE1-RESULTADOS.md`, `docs/fase1/levantamento_*.json`

### TODOs restantes no manifesto

- grd.installer.silentArgs (validar VM)
- tactrix.installer.silentArgs e uninstall

---

## [0.1.1] — 2026-08-31

### Documentacao / Testes

- Sessao de validacao A4 + A5 em maquina real (Win11 Pro 26200)
- **A4 PASS:** exit 12, 44 campos TODO listados, nenhuma alteracao no sistema
- **A5 PASS:** exit 0, relatorio DryRun completo, nenhuma alteracao no sistema
- Novos documentos:
  - `docs/SESSAO-TESTES-2026-08-31.md` — relatorio da sessao
  - `docs/ROADMAP.md` — proximos passos atualizados
- Atualizados: `MATRIZ-TESTES.md`

### Observacoes da bancada

- AV terceiros: Avast detectado (exclusao manual necessaria na instalacao real)
- HardwareID Scanmatik identificado: `USB\VID_20A2&PID_0001`
- HardwareID Tactrix identificado: `USB\VID_0403&PID_CC4D`
- Dongles Guardant presentes: `USB\VID_0A89&PID_0009`

---

## [0.1.0] — 2026-08-26

### Entrega 1 — Esqueleto + DryRun

#### Adicionado

- `installer.ps1` — script unico PowerShell 5.1 com fluxo completo §6
- `manifest.json` — esqueleto v2026.08, 4 componentes, campos TODO
- `manifest.schema.json` — esquema estrutural v1
- `build/build-exe.ps1` — wrapper PS2EXE (Fase 5)
- `FASE1-CHECKLIST.md` — procedimento de levantamento em VM
- Documentacao de analise em `docs/`:
  - INDICE-DOCUMENTACAO.md
  - IMPLEMENTACAO-v0.1.md
  - ARQUITETURA.md
  - OPERACAO.md
  - MANIFESTO.md
  - CODIGOS-SAIDA.md
  - MATRIZ-TESTES.md
  - CHANGELOG.md
- `README.md` — entrada do repositorio

#### Funcionalidades

- CLI completa: Interface, ManifestPath, SourceUri, LogPath, Force, DryRun, Rollback, SkipAvExclusion
- Inventario de ambiente §7.1
- Motor de predicados: registry, file, service, driver, j2534
- Download, SHA-256, exclusoes Defender
- Instalacao silenciosa + pnputil para `.inf`
- Idempotencia (SKIPPED + validate)
- state.json e rollback §11
- Codigos de saida §9 incluindo 50/51
- Validacao integrada J2534 e PnP §8.3/8.4

#### Testado

- A6 — exit 10 sem elevacao (PASS)

#### Documentacao

- Escopo §15 atualizado com indice de documentacao de implementacao

---

## Modelo para proximas entradas

```markdown
## [X.Y.Z] — YYYY-MM-DD

### Adicionado / Alterado / Corrigido / Documentacao

- Descricao da mudanca
- Arquivos de doc atualizados: ...
- Testes: Ax PASS/FAIL
```
