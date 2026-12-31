@echo off
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0WinUltimate.ps1"
if errorlevel 1 pause
