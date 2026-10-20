@echo off
setlocal
where flutter >nul 2>nul || (echo Flutter no esta en PATH. Instala Flutter y vuelve a ejecutar.& exit /b 1)
if not exist android\gradle\wrapper\gradle-wrapper.jar (
  set "TMP_PROJECT=%TEMP%\labflow_wrapper_%RANDOM%"
  flutter create --platforms=android --project-name wrapper_seed --org com.lidia "%TMP_PROJECT%" || exit /b 1
  copy /Y "%TMP_PROJECT%\android\gradle\wrapper\gradle-wrapper.jar" "android\gradle\wrapper\gradle-wrapper.jar" >nul || exit /b 1
  copy /Y "%TMP_PROJECT%\android\gradlew" "android\gradlew" >nul
  copy /Y "%TMP_PROJECT%\android\gradlew.bat" "android\gradlew.bat" >nul
  rmdir /S /Q "%TMP_PROJECT%"
)
flutter pub get || exit /b 1
echo Proyecto preparado. Abre esta carpeta en Android Studio.
