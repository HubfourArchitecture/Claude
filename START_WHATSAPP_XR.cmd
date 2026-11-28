@echo off
rem WhatsApp XR - central starter. Detects HoloLens 2 / Meta Quest 3 and starts the required components.
rem ExecutionPolicy Bypass applies to this single process only; no system setting is changed.
setlocal
cd /d "%~dp0"
where pwsh >nul 2>nul
if %ERRORLEVEL%==0 (
  pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\START_WHATSAPP_XR.ps1" %*
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\START_WHATSAPP_XR.ps1" %*
)
set RC=%ERRORLEVEL%
echo.
if not "%RC%"=="0" echo Exit code %RC% - see logs\ for details.
pause
exit /b %RC%
