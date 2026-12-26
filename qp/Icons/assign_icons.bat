@echo off
setlocal
rem Gives the folders of the QuickPlay list tree the icons of this folder
rem (assign_icons.py). Close QuickPlay first. Needs Python 3.
title Assign Icons
set "PY="
python -c "" >nul 2>&1 && set "PY=python"
if not defined PY py -3 -c "" >nul 2>&1 && set "PY=py -3"
if not defined PY goto :NOPY
%PY% "%~dp0assign_icons.py"
echo.
pause
exit /b 0
:NOPY
echo Python 3 was not found. Install it from python.org.
pause
exit /b 1
