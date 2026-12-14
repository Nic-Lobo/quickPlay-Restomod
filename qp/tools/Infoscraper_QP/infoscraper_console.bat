@echo off
rem Console version of the QuickPlay tool (without window): scraping for the list
rem selected in QuickPlay. Creates the work folder and opens it in Explorer; continue
rem by hand (see _info.txt). The QuickPlay tool itself is infoscraper_tool.bat (window).
rem Tool dialog: Supports Parameters on, parameter format: "%%ROMDATA%%" "%%SYSTEM%%"
title Infoscraper QP
chcp 65001 >nul
set PYTHONUTF8=1
if "%~1"=="" goto :NOARG
if "%~2"=="" goto :NOARG
rem "python" first: with some Python versions "py -3" gave an SSL certificate error with ScreenScraper
set "PY=py -3"
where python >nul 2>&1 && set "PY=python"
%PY% "%~dp0infoscraper_qp.py" --open --folder "%~1" --system "%~2"
echo.
pause
exit /b 0
:NOARG
echo No list or system given. Please start it as a QuickPlay tool (with a game
echo selected) with the parameters "%%ROMDATA%%" "%%SYSTEM%%".
pause
exit /b 1
