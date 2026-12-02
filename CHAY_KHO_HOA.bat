@echo off
setlocal DisableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0"
if not exist "%~dp0scripts\windows\Start-KhoHoa.ps1" (
  echo Thiếu bộ khởi chạy. Hãy giải nén toàn bộ KhoHoa-Launcher.zip trước khi chạy.
  echo https://github.com/cuongihere/quanlykho-nxd/releases/latest
  pause
  exit /b 1
)
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\windows\Start-KhoHoa.ps1" -AppRoot "%~dp0app"
set "NXD_EXIT_CODE=%errorlevel%"
if not "%NXD_EXIT_CODE%"=="0" pause
exit /b %NXD_EXIT_CODE%
