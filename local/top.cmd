@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0top.ps1" %*
if errorlevel 1 pause
