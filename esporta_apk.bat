@echo off
rem Esporta l'APK di debug in build\ritmo4k-debug.apk
rem e, se c'e' un telefono collegato con il debug USB attivo, lo installa.
set STRUMENTI=%~dp0..\strumenti
if not exist "%~dp0build" mkdir "%~dp0build"
"%STRUMENTI%\godot\Godot_v4.8-stable_win64_console.exe" --headless --path "%~dp0." --export-debug "Android" build/ritmo4k-debug.apk
if errorlevel 1 (
  echo Esportazione fallita.
  pause
  exit /b 1
)
echo.
echo APK pronto: %~dp0build\ritmo4k-debug.apk
"%STRUMENTI%\android-sdk\platform-tools\adb.exe" devices | find /i "	device" >nul
if errorlevel 1 (
  echo Nessun telefono collegato: copia l'APK sul telefono a mano e aprilo per installarlo.
) else (
  echo Installo sul telefono...
  "%STRUMENTI%\android-sdk\platform-tools\adb.exe" install -r "%~dp0build\ritmo4k-debug.apk"
)
pause
