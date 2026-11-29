@echo off
rem Startet die Konvertierung per Doppelklick.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Konvertieren.ps1"
echo.
pause
