@echo off
setlocal
rem Converts all PNG files of a folder to .ico (png_to_ico.py).
rem Without a folder: this folder. A folder can also be dropped onto this file.
rem Needs Python 3 with Pillow (pip install Pillow).
title PNG to ICO
set "PY="
python -c "import PIL" >nul 2>&1 && set "PY=python"
if not defined PY py -3 -c "import PIL" >nul 2>&1 && set "PY=py -3"
if not defined PY goto :NOPIL
%PY% "%~dp0png_to_ico.py" %1
echo.
pause
exit /b 0
:NOPIL
echo Python 3 with Pillow was not found.
echo Install Python 3 and then run:  pip install Pillow
pause
exit /b 1
