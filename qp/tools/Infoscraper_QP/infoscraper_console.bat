@echo off
rem Console version of the QuickPlay tool (without window): scraping for the list
rem selected in QuickPlay. Creates the work folder and opens it in Explorer; continue
rem by hand (see _info.txt). The QuickPlay tool itself is infoscraper_tool.bat (window).
rem Tool dialog: Supports Parameters on, parameter: "%%ROMDATA%%".
title Infoscraper QP
chcp 65001 >nul
set PYTHONUTF8=1
if "%~1"=="" goto :NOARG
rem "python" first: with some Python versions "py -3" gave an SSL certificate error with ScreenScraper
set "PY=py -3"
where python >nul 2>&1 && set "PY=python"
%PY% "%~dp0infoscraper_qp.py" --open --folder "%~1"
echo.
pause
exit /b 0
:NOARG
echo No list given. Please start it as a QuickPlay tool
echo with the parameter "%%ROMDATA%%".
pause
exit /b 1
