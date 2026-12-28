@echo off
rem Jharokha bina install wala - bas double-click karo
start "" powershell -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0Jharokha.ps1"
exit
