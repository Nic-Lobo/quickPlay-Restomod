@echo off
setlocal
rem QuickPlay tool: system information for the media panel from Wikipedia.
rem Saves a text file for each system and enters the texts in dats\MediaPanelCfg.ini.
rem Needs Python 3 and an internet connection.
title Get System Info
set "PY="
python -c "import sys; sys.exit(sys.version_info[0] != 3)" >nul 2>&1 && set "PY=python"
if not defined PY py -3 -c "import sys" >nul 2>&1 && set "PY=py -3"
if not defined PY goto :NOPY
%PY% "%~dp0get_system_info.py" %*
echo.
pause
exit /b 0
:NOPY
echo Python 3 was not found. Please install it from https://www.python.org
pause
exit /b 1
