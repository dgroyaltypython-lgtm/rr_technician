@echo off
setlocal
cd /d "%~dp0"
echo Preparing Android project using your installed Flutter SDK...
flutter --version
if errorlevel 1 goto failed
if not exist android\gradlew.bat (
  flutter create --platforms=android --org com.rrdigitalforge --project-name rrdf_technician .
  if errorlevel 1 goto failed
)
copy /Y android_overlay\app\src\main\AndroidManifest.xml android\app\src\main\AndroidManifest.xml >nul
if errorlevel 1 goto failed
python patch_android.py
if errorlevel 1 goto failed
python ensure_flutter_test.py
if errorlevel 1 goto failed
echo.
echo Android project prepared. Run: flutter pub get ^&^& flutter analyze ^&^& flutter build apk --release
pause
exit /b 0
:failed
echo Android project preparation failed. Check Flutter and Python installations and the error above.
pause
exit /b 1
