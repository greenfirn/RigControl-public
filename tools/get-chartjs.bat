@echo off
rem Downloads Chart.js 4.4.0 ( the charts of the dashboard ) into static\js\chart.umd.min.js so the dashboard does not load it from the jsdelivr CDN.
rem Run it once, then run tools\make-sha256sums.bat and commit + push the new file. Needs curl.exe ( part of Windows 10 / 11 ).
cd /d "%~dp0.."
set "URL=https://cdn.jsdelivr.net/npm/chart.js@4.4.0/dist/chart.umd.min.js"
set "OUT=static\js\chart.umd.min.js"
echo Downloading Chart.js 4.4.0 ...
curl.exe -fsSL --retry 2 --connect-timeout 15 "%URL%" -o "%OUT%.tmp"
if errorlevel 1 goto failed
findstr /C:"Chart.js v4.4.0" "%OUT%.tmp" >nul
if errorlevel 1 goto wrong
for %%A in ("%OUT%.tmp") do set "SIZE=%%~zA"
if %SIZE% LSS 100000 goto wrong
move /y "%OUT%.tmp" "%OUT%" >nul
echo.
echo Saved %OUT% ( %SIZE% bytes ).
echo Next: run tools\make-sha256sums.bat, then commit and push static\js\chart.umd.min.js with the other files.
goto done
:wrong
echo.
echo The downloaded file is not Chart.js 4.4.0 ( or is too small ), nothing was changed.
del "%OUT%.tmp" 2>nul
goto done
:failed
echo.
echo The download failed ( no internet, or curl.exe is missing ), nothing was changed.
del "%OUT%.tmp" 2>nul
:done
echo.
timeout /t 15
