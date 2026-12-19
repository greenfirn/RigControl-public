@echo off
setlocal enabledelayedexpansion
set LOG="%USERPROFILE%\rigcontrol_cmd.log"
REM Read entire command from STDIN (multi-line safe)
set "RAW_CMD="
set "LINE="
:read_stdin
set "temp_line="
set /p "temp_line="
if not defined temp_line goto end_read
if not defined RAW_CMD (
    set "RAW_CMD=!temp_line!"
) else (
    for /f %%a in ('copy /Z "%~dpf0" nul') do set "CR=%%a"
    set "RAW_CMD=!RAW_CMD!!CR!!temp_line!"
)
goto read_stdin
:end_read
if "!RAW_CMD!"=="" (
    echo No command received
    exit /b 1
)
for /f "tokens=1* delims=:" %%i in ('echo !RAW_CMD!') do (
    set "FIRST_LINE=%%j"
    if "!FIRST_LINE!"=="" set "FIRST_LINE=%%i"
)
echo ================================================== >> !LOG!
echo %date% %time% >> !LOG!
echo !RAW_CMD! >> !LOG!
REM Parse first line for structured commands
for /f "tokens=1,*" %%a in ("!FIRST_LINE!") do (
    set "CMD=%%a"
    set "ARG=%%b"
)
set "CMD_LOWER=!CMD!"
set "CMD_LOWER=!CMD_LOWER:A=a!"
set "CMD_LOWER=!CMD_LOWER:B=b!"
set "CMD_LOWER=!CMD_LOWER:C=c!"
set "CMD_LOWER=!CMD_LOWER:D=d!"
set "CMD_LOWER=!CMD_LOWER:E=e!"
set "CMD_LOWER=!CMD_LOWER:F=f!"
set "CMD_LOWER=!CMD_LOWER:G=g!"
set "CMD_LOWER=!CMD_LOWER:H=h!"
set "CMD_LOWER=!CMD_LOWER:I=i!"
set "CMD_LOWER=!CMD_LOWER:J=j!"
set "CMD_LOWER=!CMD_LOWER:K=k!"
set "CMD_LOWER=!CMD_LOWER:L=l!"
set "CMD_LOWER=!CMD_LOWER:M=m!"
set "CMD_LOWER=!CMD_LOWER:N=n!"
set "CMD_LOWER=!CMD_LOWER:O=o!"
set "CMD_LOWER=!CMD_LOWER:P=p!"
set "CMD_LOWER=!CMD_LOWER:Q=q!"
set "CMD_LOWER=!CMD_LOWER:R=r!"
set "CMD_LOWER=!CMD_LOWER:S=s!"
set "CMD_LOWER=!CMD_LOWER:T=t!"
set "CMD_LOWER=!CMD_LOWER:U=u!"
set "CMD_LOWER=!CMD_LOWER:V=v!"
set "CMD_LOWER=!CMD_LOWER:W=w!"
set "CMD_LOWER=!CMD_LOWER:X=x!"
set "CMD_LOWER=!CMD_LOWER:Y=y!"
set "CMD_LOWER=!CMD_LOWER:Z=z!"
if "!CMD_LOWER!"=="reboot" goto reboot_system
if "!CMD_LOWER!"=="miners" goto MINERS
if "!CMD_LOWER!"=="gpustatus" goto GPU_STATUS
if "!CMD_LOWER!"=="processes" goto PROCESSES
if "!CMD_LOWER!"=="network" goto NETWORK
if "!CMD_LOWER!"=="disks" goto DISKS
goto raw_execution
REM SYSTEM REBOOT
:reboot_system
echo Rebooting system...
shutdown /r /t 0
goto :eof
:MINERS
echo [Monitoring] miners >> !LOG!
echo Checking for miner processes...
echo.
echo ===== NVIDIA GPU Processes =====
where nvidia-smi >nul 2>nul
if !ERRORLEVEL! equ 0 (
    nvidia-smi --query-compute-apps=pid,process_name,gpu_uuid --format=csv,noheader
) else (
    echo nvidia-smi not available
)
echo.
echo ===== Windows Processes =====
tasklist | findstr /i "xmrig t-rex nbminer lolminer bzminer rigel SRBMiner SRBMiner-MULTI gminer onezerominer wildrig"
echo.
echo ===== Mining Services =====
sc query | findstr /i "miner xmrig t-rex trex nbminer lolminer bzminer rigel SRBMiner SRBMiner-MULTI gminer onezerominer wildrig"
exit /b 0
:GPU_STATUS
echo [Monitoring] gpustatus >> !LOG!
where nvidia-smi >nul 2>nul
if !ERRORLEVEL! equ 0 (
    echo ===== NVIDIA GPU Status =====
    nvidia-smi
) else (
    echo NVIDIA GPU not detected or nvidia-smi not available
    echo.
    echo ===== Generic GPU Info =====
    wmic path win32_videocontroller get name,adapterram,driverversion /format:list
)
exit /b 0
:PROCESSES
echo [Monitoring] processes >> !LOG!
echo ===== Top Processes by CPU =====
powershell "Get-Process | Sort-Object CPU -Descending | Select-Object -First 20 ProcessName,CPU,WorkingSet64,Id | Format-Table -AutoSize"
echo.
echo ===== Top Processes by Memory =====
powershell "Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 20 ProcessName,CPU,WorkingSet64,Id | Format-Table -AutoSize"
exit /b 0
:NETWORK
echo [Monitoring] network >> !LOG!
echo ===== Network Adapters =====
ipconfig | findstr /v /c:"Media disconnected"
echo.
echo ===== Active Connections =====
netstat -an | findstr /i "established"
exit /b 0
:DISKS
echo [Monitoring] disks >> !LOG!
echo ===== Disk Usage =====
wmic logicaldisk get size,freespace,caption
echo.
echo ===== Detailed Disk Info =====
powershell "Get-WmiObject Win32_LogicalDisk | Format-Table DeviceID, @{Name='Size(GB)';Expression={[math]::round($_.Size/1GB,2)}}, @{Name='Free(GB)';Expression={[math]::round($_.FreeSpace/1GB,2)}}, @{Name='Free(%)';Expression={[math]::round(($_.FreeSpace/$_.Size)*100,2)}} -AutoSize"
exit /b 0
REM RAW MULTI-LINE SHELL COMMAND (DEFAULT)
:raw_execution
echo [Raw Execution] >> !LOG!
echo Executing raw command: !RAW_CMD!
echo.
echo !RAW_CMD! | findstr /i "^powershell " >nul
if !ERRORLEVEL! equ 0 (
    !RAW_CMD!
    exit /b !ERRORLEVEL!
)
echo !RAW_CMD! | findstr /i "^cmd " >nul
if !ERRORLEVEL! equ 0 (
    !RAW_CMD!
    exit /b !ERRORLEVEL!
)
echo !RAW_CMD! | findstr /i "get- \| select- format- where- " >nul
if !ERRORLEVEL! equ 0 (
    powershell "!RAW_CMD!"
    exit /b !ERRORLEVEL!
)
for /f "tokens=1,* delims= " %%a in ("!RAW_CMD!") do (
    set "EXE=%%a"
    set "ARGS=%%b"
)
where "!EXE!" >nul 2>nul
if !ERRORLEVEL! equ 0 (
    !RAW_CMD!
    exit /b !ERRORLEVEL!
)
!RAW_CMD!
exit /b !ERRORLEVEL!
goto :eof
