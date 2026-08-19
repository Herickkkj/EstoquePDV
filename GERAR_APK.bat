@echo off
title Gerar APK - Estoque Mobile V2 Estavel
cd /d "%~dp0"

echo ==========================================
echo      ESTOQUE MOBILE V2 - APK RELEASE
echo ==========================================
echo.
echo Limpando compilacao anterior...
flutter clean

echo.
echo Baixando dependencias...
flutter pub get

if errorlevel 1 (
  echo.
  echo ERRO ao baixar dependencias.
  pause
  exit /b
)

echo.
echo Gerando APK release...
flutter build apk --release

if errorlevel 1 (
  echo.
  echo ERRO ao gerar APK.
  pause
  exit /b
)

echo.
echo ==========================================
echo APK GERADO COM SUCESSO
echo ==========================================
echo.
echo Caminho:
echo build\app\outputs\flutter-apk\app-release.apk
echo.
echo IMPORTANTE:
echo Instale por cima da versao atual.
echo NAO desinstale o Estoque Mobile antes.
echo.
pause
