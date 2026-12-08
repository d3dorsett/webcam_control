@echo off
cls
rem Step 2 - Run read-only camera diagnostic
cd /d "%~dp0"
DDDWebcamHardware.exe
pause
