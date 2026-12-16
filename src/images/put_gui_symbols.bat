@echo off
setlocal
rem Puts gui_symbols.png into the main form (see put_gui_symbols.py).
rem Needs Python 3 with Pillow.
set "PY="
python -c "import PIL" >nul 2>&1 && set "PY=python"
if not defined PY py -3 -c "import PIL" >nul 2>&1 && set "PY=py -3"
if not defined PY goto :NOPIL
%PY% "%~dp0put_gui_symbols.py"
pause
exit /b
:NOPIL
echo Python 3 with Pillow was not found. Install Pillow with:
echo   python -m pip install Pillow
pause
exit /b 1
