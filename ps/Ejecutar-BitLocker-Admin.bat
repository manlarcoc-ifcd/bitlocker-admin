@echo off
setlocal DisableDelayedExpansion
:: PowerShell comprueba el token y solo pide la elevacion si hace falta.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0bitlocker.ps1" -SolicitarElevacion
exit /b %errorlevel%
