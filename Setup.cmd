@echo off
setlocal
powershell.exe -NoProfile -STA -ExecutionPolicy RemoteSigned -File "%~dp0MusicInbox.ps1" -Setup
if errorlevel 1 pause
