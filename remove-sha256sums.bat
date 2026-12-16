@echo off
cd /d "%~dp0"
if exist "SHA256SUMS" del /q "SHA256SUMS"
if exist "tools\make-sha256sums.py" del /q "tools\make-sha256sums.py"
if exist "tools" rmdir "tools" 2>nul
echo removed SHA256SUMS and tools\make-sha256sums.py
(goto) 2>nul & del "%~f0"
