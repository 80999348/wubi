@echo off
setlocal
net session >nul 2>&1
if %errorlevel% neq 0 (
  echo Requesting administrator privileges ...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)
cd /d "%~dp0"
echo Uninstalling WangPang Wubi input method ...
"%~dp0WubiReg.exe" unregister
reg delete "HKCU\Software\Classes\Wow6432Node\CLSID\{A1B2C3D4-1A01-4A2B-9C3D-556677889900}" /f >nul 2>&1
reg delete "HKCU\Software\Classes\CLSID\{A1B2C3D4-1A01-4A2B-9C3D-556677889900}" /f >nul 2>&1
echo Done.
pause