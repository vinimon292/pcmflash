# Pacotes de instalacao

Copie os `.exe` listados no `manifest.json` para esta pasta.

## Preparacao automatica (bancada atual)

```powershell
.\scripts\fase1-preparar-pacotes.ps1
```

## Uso no instalador (testes locais)

```powershell
.\installer.ps1 -Interface scanmatik -PackageDir .\packages -DryRun
.\installer.ps1 -Interface scanmatik -PackageDir .\packages
```

Kit para VM (A1): `.\scripts\preparar-kit-vm.ps1 -Destino D:\pcmflash-kit`  
Teste A3 (hash): `.\scripts\teste-a3-integridade.ps1`

Quando `sourceUri` ainda nao estiver definido, `-PackageDir` evita download remoto.

## Arquivos esperados

| Arquivo | Componente |
|---------|------------|
| GrdDrivers.exe | grd |
| Scanmatik_2.21.21_Setup.exe | scanmatik |
| pcmflash-1.2.0.exe | pcmflash |
| openport2_setup_1024820.exe | tactrix |

SHA-256 de cada arquivo esta em `manifest.json`.
