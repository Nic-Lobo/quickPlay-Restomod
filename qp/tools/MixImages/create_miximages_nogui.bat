@echo off
setlocal
rem Creates the mix images without the editor window, with the layout saved in
rem miximages.ini (the system's own layout, otherwise the default).
rem Usage: create_miximages_nogui.bat "<screenshot folder>" ["<QuickPlay system>"]
rem As QuickPlay tool: parameters "%%MEDIADIR:Screenshots%%" "%%SYSTEM%%"
title Create MixImages
if "%~1"=="" goto :NOARG
for %%I in ("%~1\..") do set "BASE=%%~fI"
echo Media folder: "%BASE%"
echo.
if not exist "%BASE%\mix3images\" goto :RUN
echo WARNING: the folder mix3images already exists.
echo Existing images with the same name will be overwritten.
echo.
choice /c YN /m "Continue anyway"
if errorlevel 2 goto :CANCEL
echo.
:RUN
set "PY="
python -c "import PIL" >nul 2>&1 && set "PY=python"
if not defined PY py -3 -c "import PIL" >nul 2>&1 && set "PY=py -3"
if not defined PY goto :NOPIL
%PY% "%~dp0miximages.py" "%BASE%" --system "%~2"
echo.
pause
exit /b 0
:CANCEL
echo Cancelled, nothing was changed.
pause
exit /b 0
:NOPIL
echo Python 3 with Pillow was not found.
echo Install Python 3 and then run:  pip install Pillow
pause
exit /b 1
:NOARG
echo No folder given. Start it with the screenshot folder as parameter,
echo as QuickPlay tool with "%%MEDIADIR:Screenshots%%".
pause
exit /b 1
