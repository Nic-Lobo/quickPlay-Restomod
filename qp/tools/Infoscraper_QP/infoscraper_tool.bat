@echo off
setlocal
rem QuickPlay tool: opens the Infoscraper QP window (infoscraper_gui.py) for the list
rem selected in QuickPlay: prepare, scrape, check the changes, copy back.
rem Tool dialog: Supports Parameters on, parameter format: "%%ROMDATA%%" "%%SYSTEM%%"
rem (%%SYSTEM%% = system of the emulator of the selected game: a game must be selected).
rem The console version without window is infoscraper_console.bat.
rem "python" first: with some Python versions "py -3" gave an SSL certificate error with ScreenScraper
title Infoscraper QP
set "PYW="
python -c "import tkinter" >nul 2>&1 && set "PYW=pythonw"
if not defined PYW py -3 -c "import tkinter" >nul 2>&1 && set "PYW=pyw -3"
if not defined PYW goto :NOPY
start "" %PYW% "%~dp0infoscraper_gui.py" "%~1" "%~2"
exit /b 0
:NOPY
echo Python 3 with tkinter was not found.
echo Install Python 3 from python.org (tcl/tk is included).
pause
exit /b 1
