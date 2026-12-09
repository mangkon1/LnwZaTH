@echo off
rem LnwZaTH launcher. Double-click for the window; add -NoGui for console mode.
rem   LnwZaTH.cmd                 open the launcher window
rem   LnwZaTH.cmd -NoGui          play with the saved settings (no window)
rem   LnwZaTH.cmd -ChangeFolder   pick a different game folder
rem   LnwZaTH.cmd -NoGui -Preset rx9060xt16-performance -Resolution 4k -FrameGen 2x
title LnwZaTH
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0LnwZaTH.ps1" %*
exit /b %ERRORLEVEL%
