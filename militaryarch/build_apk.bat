@echo off
REM APK لمعمارية arm64 فقط — تجنّب Out of memory من بناء arm + arm64 + x64 مع بعض.
cd /d "%~dp0"
flutter build apk --release --target-platform android-arm64
echo.
echo APK: build\app\outputs\flutter-apk\app-release.apk
pause
