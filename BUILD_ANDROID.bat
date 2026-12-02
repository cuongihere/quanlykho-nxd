@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"
where flutter >nul 2>nul
if errorlevel 1 (
  echo Cần Flutter 3.50.1 và Android SDK. Xem docs\HUONG_DAN_CHAY.md.
  pause
  exit /b 1
)
call flutter pub get
if errorlevel 1 goto failed
call flutter analyze
if errorlevel 1 goto failed
call flutter test
if errorlevel 1 goto failed
call flutter build apk --debug
if errorlevel 1 goto failed
echo APK thử nghiệm: build\app\outputs\flutter-apk\app-debug.apk
pause
exit /b 0
:failed
echo Build dừng vì lỗi phía trên. Chưa tạo APK mới.
pause
exit /b 1
