@echo off
fltmc >nul 2>&1
if %errorlevel% neq 0 (
  powershell.exe -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)
chcp 65001 >nul
echo 阻断 BE 更新流量，让"无法更新/是否仍要启动"弹窗立刻出现，并自动点"是"。
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0skip_be_update.ps1"
echo.
pause
