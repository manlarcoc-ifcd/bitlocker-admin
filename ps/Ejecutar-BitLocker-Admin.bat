@echo off
:: ==============================================
:: Ejecuta bitlocker.ps1 como Administrador
:: ==============================================

:: Comprobar permisos de administrador
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Solicitando permisos de administrador...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs -WorkingDirectory '%~dp0'"
    exit /b
)

:: Usar la ruta donde se encuentra este .bat
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Set-Location -LiteralPath '%~dp0'; & '%~dp0bitlocker.ps1'"
