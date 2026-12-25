@echo off
setlocal
rem QuickPlay tool "1 Click QP to ES": sets up QuickPlay from an ES-DE installation
rem (oneclick_qp_es.py). Asks before anything is changed. Can be started without QuickPlay.
rem Tool dialog: no parameters needed.
rem Needs Python 3 with tkinter (part of the Python installer from python.org).
title 1 Click QP to ES
set "PYW="
python -c "import tkinter" >nul 2>&1 && set "PYW=pythonw"
if not defined PYW py -3 -c "import tkinter" >nul 2>&1 && set "PYW=pyw -3"
if not defined PYW goto :NOPY
start "" %PYW% "%~dp0oneclick_qp_es.py"
exit /b 0
:NOPY
echo Python 3 with tkinter was not found.
echo Install Python 3 from python.org (tcl/tk is included).
pause
exit /b 1
