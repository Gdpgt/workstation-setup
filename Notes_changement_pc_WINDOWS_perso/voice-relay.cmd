@echo off
where pwsh >nul 2>&1 && set "PS_EXE=pwsh" || set "PS_EXE=powershell"
%PS_EXE% -NoProfile -ExecutionPolicy Bypass -File "%~dp0Invoke-VoiceRelay.ps1" %*
