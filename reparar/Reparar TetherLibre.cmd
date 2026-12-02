@echo off
rem Repara TetherLibre: necesita permiso de administrador (Windows lo pide).
net session >nul 2>&1
if %errorlevel% neq 0 (
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0reparar-tetherlibre.ps1"
echo.
pause
