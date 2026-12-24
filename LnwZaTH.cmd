@echo off
rem LnwZaTH launcher. Double-click for the window (no console); add -NoGui for console mode.
if "%~1"=="" (
    start "" wscript.exe "%~dp0LnwZaTH.vbs"
    exit /b 0
)
title LnwZaTH
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0LnwZaTH.ps1" %*
exit /b %ERRORLEVEL%
