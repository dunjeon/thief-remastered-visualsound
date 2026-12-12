@echo off
rem Visual Sound - installer for Thief: The Dark Project Remastered
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer\install.ps1" install %*
echo.
pause
