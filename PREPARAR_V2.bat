@echo off
title Estoque Mobile V2 Corrigida
cd /d "%~dp0"
where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter nao encontrado.
  pause
  exit /b
)
echo Preparando o mesmo app Android da V1...
flutter create . --platforms=android --org com.example
echo.
flutter pub get
echo.
echo Pronto. NAO desinstale a V1.
echo Rode: flutter run -d ID_DO_CELULAR
pause
