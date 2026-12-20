@echo off
title RigControl Agent - update the tray icon app
cd /d "%~dp0"
set "DIR=%~dp0"
set "DIR=%DIR:~0,-1%"
set "NOPAUSE="
if /i "%~1"=="--nopause" set "NOPAUSE=1"
set "TRAYEXE=%DIR%\RigControl Tray.exe"
set "TRAYPYW=%DIR%\.venv\Scripts\pythonw.exe"

echo == downloading the newest tray files ==
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $b='https://raw.githubusercontent.com/greenfirn/RigControl-public/main'; $sums=@{}; try { (Invoke-WebRequest -UseBasicParsing \"$b/SHA256SUMS\").Content -split \"`n\" | ForEach-Object { $t=$_.Trim() -split '\s+'; if ($t.Count -ge 2) { $sums[$t[1].TrimStart('*')]=$t[0] } } } catch { Write-Host 'WARNING: SHA256SUMS not downloaded, files are not verified.' }; $ok=$true; foreach ($f in 'rigcontrol_tray.py','rigcontrol_tray.ico','tray-version.txt','build-tray.bat') { $rel='rigcontrol_agent/windows/'+$f; $tmp=Join-Path '%DIR%' ($f+'.download'); try { Invoke-WebRequest -UseBasicParsing \"$b/$rel\" -OutFile $tmp; $h=(Get-FileHash $tmp -Algorithm SHA256).Hash; if ($sums.ContainsKey($rel) -and $sums[$rel] -ne $h.ToLower()) { Write-Host \"ERROR: $f sha256 does not match, skipped\"; Remove-Item $tmp; $ok=$false; continue }; Move-Item $tmp (Join-Path '%DIR%' $f) -Force; Write-Host \"updated $f\" } catch { Write-Host \"ERROR: could not download $f\"; Remove-Item $tmp -ErrorAction SilentlyContinue; $ok=$false } }; if (-not $ok) { exit 1 }"
if errorlevel 1 (
    echo Some files were not updated, continuing with what is here.
)

rem rebuild the exe when there is one ( the exe holds a copy of rigcontrol_tray.py ), this also stops the running tray
if exist "%TRAYEXE%" (
    call "%DIR%\build-tray.bat" --nopause
    if errorlevel 1 (
        if not defined NOPAUSE timeout /t 10
        exit /b 1
    )
) else (
    echo == stopping the running tray app ==
    taskkill /f /t /im "RigControl Tray.exe" >nul 2>&1
    powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { ( $_.CommandLine -like '*rigcontrol_tray.py*' -or $_.Name -eq 'RigControl Tray.exe' ) -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
    timeout /t 2 /nobreak >nul
)

powershell -NoProfile -Command "if (Get-CimInstance Win32_Process | Where-Object { ( $_.CommandLine -like '*rigcontrol_tray.py*' -or $_.Name -eq 'RigControl Tray.exe' ) -and $_.ProcessId -ne $PID }) { exit 1 }"
if errorlevel 1 (
    echo ERROR: a tray app is still running and could not be ended ^( it was started as administrator, the install-service.bat one is^). Run update-tray.bat as administrator once, or end it in Task Manager. Not starting a second one.
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)
if exist "%TRAYEXE%" (
    reg query "HKLM\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" 2>nul | find /i "RigControl Tray.exe" >nul
    if errorlevel 1 (
        reg query "HKLM\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" >nul 2>&1
        if not errorlevel 1 (
            reg add "HKLM\Software\Microsoft\Windows\CurrentVersion\Run" /v "RigControl Tray" /t REG_SZ /d "\"%TRAYEXE%\"" /f >nul 2>&1
            if errorlevel 1 (
                echo NOTE: the startup entry still starts the python script ^( "pythonw.exe" in Task Manager ^), run update-tray.bat or install-service.bat as administrator once to point it at RigControl Tray.exe.
            ) else (
                echo The startup entry now starts RigControl Tray.exe.
            )
        )
    )
)
echo == starting the tray app ==
if exist "%TRAYEXE%" (
    start "" "%TRAYEXE%"
) else if exist "%DIR%\rigcontrol_tray.py" if exist "%TRAYPYW%" (
    start "" "%TRAYPYW%" "%DIR%\rigcontrol_tray.py"
) else (
    echo ERROR: no RigControl Tray.exe and no rigcontrol_tray.py + .venv found, run install-service.bat as administrator first.
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)
echo Done. The service and the startup entry are untouched.
if not defined NOPAUSE timeout /t 10
exit /b 0
