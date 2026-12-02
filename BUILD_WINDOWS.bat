@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"
where flutter >nul 2>nul
if errorlevel 1 (
  echo Cần Flutter 3.50.1 và Visual Studio có Desktop development with C++.
  pause
  exit /b 1
)
call flutter pub get
if errorlevel 1 goto failed
call flutter analyze
if errorlevel 1 goto failed
call flutter test
if errorlevel 1 goto failed
call flutter build windows --release
if errorlevel 1 goto failed
echo Đã tạo ứng dụng tại build\windows\x64\runner\Release.
echo Giữ nguyên toàn bộ thư mục Release khi sao chép ứng dụng.
pause
exit /b 0
:failed
echo Build dừng vì lỗi phía trên. Chưa tạo bản cài mới.
pause
exit /b 1
