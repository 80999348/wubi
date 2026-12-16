@echo off
setlocal
net session >nul 2>&1
if %errorlevel% neq 0 (
  echo Requesting administrator privileges ...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)
cd /d "%~dp0"
echo ================================================
echo   Installing Wubi 86 input method (TSF)
echo ================================================
"%~dp0WubiReg.exe" register
echo.
echo Done. Press Win+Space or click the language bar to pick "五笔输入法".
pause