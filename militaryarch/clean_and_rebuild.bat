@echo off
echo Cleaning Flutter project...
flutter clean

echo Getting dependencies...
flutter pub get

echo Building for Android (arm64 only)...
flutter build apk --release --target-platform android-arm64

echo Done! You can now run: flutter run
pause 