@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo ============================================
echo  Romo assets: manifest update + push
echo ============================================
powershell -NoProfile -ExecutionPolicy Bypass -File ".\tools\update-and-push.ps1"
echo.
echo (band karne ke liye koi bhi key dabao)
pause >nul
