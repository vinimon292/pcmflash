@echo off
setlocal EnableExtensions
title PCMflash Setup
cd /d "%~dp0"

net session >nul 2>&1
if errorlevel 1 (
  echo.
  echo Precisa de administrador.
  echo Vai abrir o UAC: clique em SIM.
  echo.
  powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -LiteralPath '%~f0' -WorkingDirectory '%~dp0.' -Verb RunAs"
  if errorlevel 1 (
    echo.
    echo UAC recusado ou falhou. Clique com o botao direito
    echo em iniciar-kit.cmd e escolha Executar como administrador.
    echo.
    pause
    exit /b 10
  )
  exit /b 0
)

echo.
echo Pasta do kit: %CD%
echo.

if not exist "%~dp0manifest.json" (
  echo ERRO: manifest.json nao esta nesta pasta.
  echo A pasta certa tem iniciar-kit.cmd, manifest.json, installer.ps1 e packages.
  echo.
  pause
  exit /b 12
)

if not exist "%~dp0installer.ps1" (
  echo ERRO: installer.ps1 nao esta nesta pasta.
  echo Extraia o ZIP completo em C:\pcmflash-kit.
  echo.
  pause
  exit /b 12
)

if not exist "%~dp0packages\" (
  echo ERRO: pasta packages nao encontrada.
  echo Extraia o ZIP completo, nao so o iniciar-kit.cmd.
  echo.
  pause
  exit /b 12
)

if exist "%~dp0confiar-certificado-oficina.ps1" (
  echo Registrando certificado da oficina...
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0confiar-certificado-oficina.ps1"
  if errorlevel 1 (
    echo Aviso: certificado nao registrado. O instalador vai tentar de novo.
    echo.
  )
)

echo Iniciando o instalador. A janela fica aberta.
echo.
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0installer.ps1"
set "ERR=%ERRORLEVEL%"

echo.
echo Instalador encerrou. Codigo: %ERR%
echo Log: C:\ProgramData\OficinaBinaria\pcmflash-setup\
echo.
pause
exit /b %ERR%
