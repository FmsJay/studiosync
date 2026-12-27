@echo off
set HERE=%~dp0
if exist "%HERE%install_windows.ps1" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%install_windows.ps1"
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference = 'Stop'; $f = Join-Path $env:TEMP 'studiosync_install.ps1'; Invoke-WebRequest -UseBasicParsing 'https://github.com/FmsJay/studiosync/raw/v0.74.1/installer/install_windows.ps1' -OutFile $f; & $f"
)
echo.
pause
