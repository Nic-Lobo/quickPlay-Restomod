@echo off
setlocal
rem QuickPlay tool: opens the Theme Switcher (theme_switcher.py) - twenty presets for
rem the colours and fonts of QuickPlay (lists and media panel).
rem Tool dialog: no parameters needed.
rem Needs Python 3 with tkinter (part of the Python installer from python.org).
title Theme Switcher
set "PYW="
python -c "import tkinter" >nul 2>&1 && set "PYW=pythonw"
if not defined PYW py -3 -c "import tkinter" >nul 2>&1 && set "PYW=pyw -3"
if not defined PYW goto :NOPY
start "" %PYW% "%~dp0theme_switcher.py" %*
exit /b 0
:NOPY
echo Python 3 with tkinter was not found.
echo Install Python 3 from python.org (tcl/tk is included).
pause
exit /b 1
