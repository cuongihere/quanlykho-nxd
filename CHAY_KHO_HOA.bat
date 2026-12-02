@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"
if exist "quanlykho_nxd.exe" (
  start "Kho Hoa Gia Đình" "quanlykho_nxd.exe"
  exit /b 0
)
if exist "build\windows\x64\runner\Release\quanlykho_nxd.exe" (
  start "Kho Hoa Gia Đình" "build\windows\x64\runner\Release\quanlykho_nxd.exe"
  exit /b 0
)
where flutter >nul 2>nul
if errorlevel 1 (
  echo Chưa có bản chạy. Tải KhoHoa-Windows từ GitHub Actions rồi giải nén toàn bộ.
  echo Hướng dẫn: docs\HUONG_DAN_CHAY.md
  pause
  exit /b 1
)
call flutter pub get
if errorlevel 1 goto failed
call flutter run -d windows
if errorlevel 1 goto failed
exit /b 0
:failed
echo Không khởi động được. Xem lỗi phía trên và docs\HUONG_DAN_CHAY.md.
pause
exit /b 1
