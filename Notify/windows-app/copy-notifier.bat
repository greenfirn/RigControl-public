@echo off
title RigControl Notifier - copy the built exe out of the repo folder
set "SRC=%~dp0RigControl Notifier.exe"
set "DEST=C:\rigcontrol\RigControl Notifier"
if not "%~1"=="" set "DEST=%~1"

if not exist "%SRC%" (
    echo ERROR: "%SRC%" not found, run build-notifier.bat first.
    pause
    exit /b 1
)

echo == stopping the running app ==
echo ^( use Exit in its tray menu first if the dashboard refresh interval was changed from the app, a forced stop does not put it back ^)
taskkill /f /t /im "RigControl Notifier.exe" >nul 2>&1
timeout /t 2 /nobreak >nul

if not exist "%DEST%" mkdir "%DEST%"
if errorlevel 1 (
    echo ERROR: could not create "%DEST%".
    pause
    exit /b 1
)

echo == copying to "%DEST%" ==
copy /y "%SRC%" "%DEST%\RigControl Notifier.exe" >nul
if errorlevel 1 (
    echo ERROR: the copy failed.
    pause
    exit /b 1
)

echo == startup entry now points at the new location ==
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Notifier" /t REG_SZ /d "\"%DEST%\RigControl Notifier.exe\" --startup" /f >nul

echo == starting "%DEST%\RigControl Notifier.exe" ==
start "" explorer.exe "%DEST%\RigControl Notifier.exe"
echo Done.
timeout /t 5
exit /b 0
