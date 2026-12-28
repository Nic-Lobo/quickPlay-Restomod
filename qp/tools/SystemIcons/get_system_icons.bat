@echo off
setlocal
rem QuickPlay tool: folder icons from the RetroArch icons (see get_system_icons.py).
rem Close QuickPlay first. Needs Python 3 with Pillow (pip install Pillow).
title Get System Icons
set "PY="
python -c "import PIL" >nul 2>&1 && set "PY=python"
if not defined PY py -3 -c "import PIL" >nul 2>&1 && set "PY=py -3"
if not defined PY goto :NOPIL
%PY% "%~dp0get_system_icons.py" %*
echo.
pause
exit /b 0
:NOPIL
echo Python 3 with Pillow was not found.
echo Install Python 3 and then run:  pip install Pillow
pause
exit /b 1
