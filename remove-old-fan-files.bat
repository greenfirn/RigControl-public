@echo off
cd /d "%~dp0"
if exist "rigcontrol_agent\windows\rigcontrol_fan_control_win.py" del /q "rigcontrol_agent\windows\rigcontrol_fan_control_win.py"
if exist "rigcontrol_agent\windows\rigcontrol_fan_curve_win.py" del /q "rigcontrol_agent\windows\rigcontrol_fan_curve_win.py"
echo removed the old rigcontrol_agent\windows\rigcontrol_fan_*.py ( they are in rigcontrol_agent\windows\fan now )
(goto) 2>nul & del "%~f0"
