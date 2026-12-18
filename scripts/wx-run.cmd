@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0wx-run.ps1" %*
exit /b %ERRORLEVEL%
