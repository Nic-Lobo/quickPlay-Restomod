@echo off
setlocal
rem QuickPlay tool "System Tab and Icons": images, icons and information of the systems
rem (system_tab_icons.py). Tool dialog: no parameters needed.
rem Needs Python 3 with tkinter (part of the Python installer from python.org) and
rem Pillow (pip install Pillow).
title System Tab and Icons
set "PYW="
python -c "import tkinter" >nul 2>&1 && set "PYW=pythonw"
if not defined PYW py -3 -c "import tkinter" >nul 2>&1 && set "PYW=pyw -3"
if not defined PYW goto :NOPY
start "" %PYW% "%~dp0system_tab_icons.py"
exit /b 0
:NOPY
echo Python 3 with tkinter was not found.
echo Install Python 3 from python.org (tcl/tk is included).
pause
exit /b 1
