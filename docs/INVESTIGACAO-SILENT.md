# Investigacao — silent Inno e Burn

**Data:** 2026-09-08  
**Motivo:** no A1 (PC limpo, usuario `supor`) os tres setups sairam 0 em 1–2 s sem instalar. Sem silent real o `pcmflash-setup.exe` nao prepara o cliente sozinho.

## Como o installer dispara o vendor hoje

`Invoke-ComponentInstaller` le `installer.silentArgs` do manifesto, opcionalmente acrescenta log nativo (`/LOG=` Inno, `/log:` Burn) e faz `Start-Process` no `.exe` copiado para `%TEMP%`. Sucesso e o exit code do processo + predicados `validate`.

O A1 mostrou o buraco: **exit 0 nao significa arquivos publicados**.

## Evidencia nas strings dos .exe (somente leitura)

| Pacote | Motor | Switches no binario |
|--------|-------|---------------------|
| `GrdDrivers.exe` | WiX Burn (`WixBurn`, `WixBundle`, `Package Cache`) | `/quiet` `/passive` `/repair` `/uninstall` `/norestart` `/log:` `-quiet` `-repair` `-uninstall` |
| `Scanmatik_2.21.21_Setup.exe` | Inno Setup **5.5.7 (u)** | `/SP-` `/VERYSILENT` `/SILENT` `/SUPPRESSMSGBOXES` `/NORESTART` `/DIR=` `/LOG` |
| `pcmflash-1.4.8.exe` | Inno Setup **5.5.7** | iguais ao Scanmatik |

`/install` **nao aparece** na lista de switches do Burn. Entrou no manifesto como espelho do uninstall (`/uninstall /quiet`) — isso viola a regra de so usar o observado.

`/SP-` aparece no help do Inno embutido no exe: desliga o prompt inicial "This will install...".

## Causas (ordem de probabilidade)

1. **`WindowStyle = Hidden` no nosso `Start-Process`**  
   O Escopo §8.1 pede `-Wait -PassThru`, sem Hidden. Hidden bate com o sintoma: Inno e Burn saem 0 em ~1 s nos tres componentes. A UI (`Start-Process` sem Hidden) instalou.

2. **Burn com `/install`**  
   Switch nao observado. Acao padrao do Burn ao rodar o bundle e instalar. `/quiet /norestart` ja bastam. `/repair` continua valido (esta no exe).

3. Defender no TEMP — so explica a primeira falha do `Get-FileHash` no `GrdDrivers.exe`, nao o Inno que calculou SHA e mesmo assim nao copiou arquivos.

4. Inno ja registrado / no-op — no A1 o detect era AUSENTE; nao era "ja instalado".

## O que mudou no codigo (2026-09-08)

- `Start-Process` sem `WindowStyle Hidden`
- `grd.installer.kind = burn`; silent = `/quiet /norestart` (sem `/install`)
- Scanmatik e PCMflash: `/SP-` antes de `/VERYSILENT`
- Log nativo: Inno `/LOG=`, Burn `/log:` no TEMP do setup

## Como retestar (nao usar a bancada de producao)

Precisa de PC/VM **sem** os tres produtos, ou desinstalar antes. `-Force` nesta bancada reinstala drivers em maquina em uso.

1. Copiar `installer.ps1` e `manifest.json` novos para `C:\pcmflash-kit`
2. Admin:

```powershell
C:\pcmflash-kit\installer.ps1 -Interface scanmatik -PackageDir C:\pcmflash-kit\packages
echo "INSTALL EXIT: $LASTEXITCODE"
```

3. Colar o bloco `=== SUMARIO ===` e, se falhar, o `*-inno.log` / `*-burn.log` em `%TEMP%\pcmflash-setup-*`

**Meta:** INSTALLED x3 (nao SKIPPED), exit 0, sem abrir janela de setup.

Se `/quiet` do Burn ainda for no-op com janela visivel, o proximo candidato observado e `/passive` (esta no exe; ainda nao testado).
