@echo off
setlocal
rem QuickPlay tool: opens the MixImages layout editor (miximages_gui.py) for the
rem media folder one level above the given screenshot folder. There you arrange
rem screenshot, box and cartridge with the mouse and create the mix images.
rem Tool dialog: Supports Parameters on, parameters: "%%MEDIADIR:Screenshots%%" "%%SYSTEM%%"
rem (the system name is optional; without it it is taken from the media folder).
rem Needs Python 3 with Pillow (pip install Pillow).
title MixImages
if "%~1"=="" goto :NOARG
for %%I in ("%~1\..") do set "BASE=%%~fI"
set "PYW="
python -c "import tkinter, PIL" >nul 2>&1 && set "PYW=pythonw"
if not defined PYW py -3 -c "import tkinter, PIL" >nul 2>&1 && set "PYW=pyw -3"
if not defined PYW goto :NOPY
start "" %PYW% "%~dp0miximages_gui.py" "%BASE%" "%~2"
exit /b 0
:NOPY
echo Python 3 with tkinter and Pillow was not found.
echo Install Python 3 from python.org and then run:  pip install Pillow
pause
exit /b 1
:NOARG
echo No folder given. Please start it as a QuickPlay tool
echo with the parameter "%%MEDIADIR:Screenshots%%".
pause
exit /b 1
