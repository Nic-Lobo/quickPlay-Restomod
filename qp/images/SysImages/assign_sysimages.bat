@echo off
setlocal
rem Enters the pictures of this folder as system images in dats\MediaPanelCfg.ini
rem (assign_sysimages.py). Needs Python 3.
title Assign System Images
set "PY="
python -c "" >nul 2>&1 && set "PY=python"
if not defined PY py -3 -c "" >nul 2>&1 && set "PY=py -3"
if not defined PY goto :NOPY
%PY% "%~dp0assign_sysimages.py"
echo.
pause
exit /b 0
:NOPY
echo Python 3 was not found. Install it from python.org.
pause
exit /b 1
