# Teste A1 — Instalacao do zero em VM limpa

**Objetivo:** primeira instalacao real (`INSTALLED`, nao `SKIPPED`) da interface scanmatik.  
**Pre-requisito:** bancada ja validou A2 (2026-09-01, exit 0 / SKIPPED x3).  
**Nao execute `-Force` na bancada de producao** — reinstala drivers e aplicativos em maquina em uso.

---

## Por que VM

Nesta bancada os tres componentes ja existem. O instalador corretamente faz SKIPPED.  
A1 so e verdadeiro quando:

- Windows sem GrdDrivers / Scanmatik / PCMflash
- snapshot restauravel
- Scanmatik SM-2 disponivel para plug in/out (A7 depois)

---

## 1. Preparar o kit nesta maquina

PowerShell (nao precisa ser admin):

```powershell
cd "c:\Users\bina1\Documents\Automatização softwares\PCMFlash"
.\scripts\preparar-kit-vm.ps1 -Destino D:\pcmflash-kit
```

Troque `D:\` por um pendrive ou pasta compartilhada com a VM. O kit contem:

- `installer.ps1`
- `manifest.json`
- `packages\GrdDrivers.exe`
- `packages\Scanmatik_2.21.21_Setup.exe`
- `packages\pcmflash-1.4.8.exe`
- `packages\openport2_setup_1024820.exe`

---

## 2. VM

| Item | Valor |
|------|-------|
| SO | Windows 10 22H2 ou Windows 11 23H2/24H2, x64 |
| Usuario | Administrador local |
| Snapshot | Tirar **antes** do primeiro `installer.ps1` sem DryRun |
| Secure Boot / HVCI | Desligados no primeiro A1 (A8 e teste separado) |
| Antivirus | Se houver AV de terceiros, exclusao da pasta do kit e de `C:\Program Files (x86)\Scanmatik` e `C:\Program Files (x86)\PCMflash` |
| Hardware | Scanmatik SM-2 conectado na hora da validacao PnP (ausente gera WARN, exit 0) |

Copie o kit para `C:\pcmflash-kit` dentro da VM.

---

## 3. Comandos na VM (PowerShell **como administrador**)

```powershell
cd C:\pcmflash-kit

# 3.1 DryRun — exit 0; detect AUSENTE nos 3
.\installer.ps1 -Interface scanmatik -PackageDir .\packages -DryRun
echo "DRYRUN EXIT: $LASTEXITCODE"

# 3.2 Instalacao — meta INSTALLED (nao SKIPPED)
.\installer.ps1 -Interface scanmatik -PackageDir .\packages
echo "INSTALL EXIT: $LASTEXITCODE"
```

**Resultado esperado A1:**

| Campo | Valor |
|-------|-------|
| Exit | **0** ou **3010** (reinicio pendente) |
| grd | INSTALLED |
| scanmatik | INSTALLED |
| pcmflash | INSTALLED |
| J2534 | vendor `Scanmatik - SM2 USB` |

Se exit for 3010: reinicie a VM e abra o PCMflash manualmente.

**Validacao manual:** PCMflash abre e lista a interface Scanmatik.

---

## 4. Imediatamente apos A1 (mesma VM, mesmo snapshot nao restaurado)

```powershell
# A2 — segunda execucao, sem -Force
.\installer.ps1 -Interface scanmatik -PackageDir .\packages
echo "A2 EXIT: $LASTEXITCODE"
# Esperado: exit 0, SKIPPED x3
```

---

## 5. A3 nesta bancada — PASS 2026-09-08

A3 **nao instala**: corrompe so uma copia temporaria de `GrdDrivers.exe` e espera exit 21.
Evidencia: SHA `1c7e7090...` divergente, etapa integridade, A3 EXIT 21, script PASS 0.

```powershell
cd "c:\Users\bina1\Documents\Automatização softwares\PCMFlash"
.\scripts\teste-a3-integridade.ps1
echo "A3 SCRIPT EXIT: $LASTEXITCODE"
```

Executar como administrador. Esperado: log `Hash SHA-256 divergente` e **exit 21**.  
A pasta original `packages\` nao e alterada.

---

## 6. Silent args observados (A1 2026-09-03)

| Componente | Motor (strings no exe) | Args no manifesto | Status no PC limpo |
|------------|------------------------|-------------------|--------------------|
| grd | WiX Burn | `/quiet /norestart` | **PASS** 2026-09-08: INSTALLED, exit 0 (sem `/install`, sem Hidden) |
| scanmatik | Inno 5.6.1 (u) | `/SP- /VERYSILENT /SUPPRESSMSGBOXES /NORESTART` | **PASS** 2026-09-08: log Inno `Installation process succeeded` + J2534 `Scanmatik - SM2 USB`. Stub sai em <1s; o filho `._cache_` termina a copia. |
| pcmflash | Inno 5.5.7 | igual scanmatik | **PASS** 2026-09-08: INSTALLED, log Inno `Installation process succeeded` |
| tactrix | NSIS (`Nullsoft` + `/S`) | `/S` | nao entra no A1 scanmatik |

**A1 hibrido (PASS):** apos instalar os 3 pela janela, `installer.ps1` detect+validate OK, SKIPPED x3, exit 0 (log `pcmflash-setup_20260903-172212.log`). J2534 `Scanmatik - SM2 USB` valido. USB SM-2 desconectado gerou WARN (A7). **PCMflash abriu e listou a interface Scanmatik.**

Se A1 falhar no grd com exit 30/50: anotar o exit do `GrdDrivers.exe` no log e nao mudar o manifesto ate haver evidencia.

---

## 7. O que colar de volta no chat

1. `DRYRUN EXIT` e `INSTALL EXIT`
2. Bloco `=== SUMARIO ===` ate o fim
3. Qualquer linha `[ERROR]`
4. Se A1 PASS: se o PCMflash abriu e viu o Scanmatik (sim/nao)
