@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0requisitos.ps1" %*
pause
