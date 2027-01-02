@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Watch.ps1"
if errorlevel 1 pause
