@echo off
cd /d "%~dp0"
if exist "rigcontrol_agent\windows\rigcontrol_miner_control_win.py" del /q "rigcontrol_agent\windows\rigcontrol_miner_control_win.py"
echo removed the old rigcontrol_agent\windows\rigcontrol_miner_control_win.py ( it is in rigcontrol_agent\windows\miner-control now )
(goto) 2>nul & del "%~f0"
