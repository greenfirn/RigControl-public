@echo off
title RigControl Agent - get the newest update.bat
cd /d "%~dp0"
set "NOPAUSE="
if /i "%~1"=="--nopause" set "NOPAUSE=1"
set "BASE=https://raw.githubusercontent.com/greenfirn/RigControl-public/main"
if defined RIGCONTROL_RAW_BASE set "BASE=%RIGCONTROL_RAW_BASE%"

curl.exe --version >nul 2>&1
if errorlevel 1 (
    echo ERROR: curl.exe not found, it comes with Windows 10 and later. Nothing was changed.
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)

echo == downloading update.bat ==
curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%BASE%/rigcontrol_agent/windows/update.bat" -o "update.bat.download"
if errorlevel 1 (
    echo ERROR: could not download update.bat, nothing was changed.
    del /q "update.bat.download" >nul 2>&1
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)

set "WANT="
set "GOT="
curl.exe %RIGCONTROL_CURL_OPTS% -fsSL "%BASE%/SHA256SUMS" -o "update.sha256sums"
if errorlevel 1 goto :nosums
for /f "tokens=1,2" %%A in ('type "update.sha256sums"') do if "%%B"=="rigcontrol_agent/windows/update.bat" set "WANT=%%A"
if not defined WANT goto :notlisted
for /f "skip=1 tokens=*" %%H in ('certutil -hashfile "update.bat.download" SHA256') do if not defined GOT set "GOT=%%H"
set "GOT=%GOT: =%"
if /i not "%GOT%"=="%WANT%" goto :badsum
echo update.bat sha256 ok
goto :replace
:nosums
echo WARNING: SHA256SUMS could not be downloaded, update.bat is not verified.
goto :replace
:notlisted
echo WARNING: update.bat is not listed in SHA256SUMS, it is not verified.
goto :replace
:badsum
echo ERROR: update.bat does not match SHA256SUMS, nothing was changed. Run it again, right after a push GitHub can serve an old copy for a moment.
del /q "update.bat.download" "update.sha256sums" >nul 2>&1
if not defined NOPAUSE timeout /t 10
exit /b 1
:replace
del /q "update.sha256sums" >nul 2>&1

move /y "update.bat.download" "update.bat" >nul
if errorlevel 1 (
    echo ERROR: could not replace update.bat.
    if not defined NOPAUSE timeout /t 10
    exit /b 1
)
echo update.bat is now the newest version, run update.bat next.
if not defined NOPAUSE timeout /t 10
