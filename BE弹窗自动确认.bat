@echo off
chcp 65001 >nul
title BE dialog auto-confirm - close this window to stop
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0watch_be_dialog.ps1"
pause
