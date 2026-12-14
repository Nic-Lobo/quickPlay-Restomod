@echo off
rem Test run: shows what would be created. Changes nothing.
chcp 65001 >nul
set PYTHONUTF8=1
where py >nul 2>&1
if %errorlevel%==0 goto :py
python "%~dp0infoscraper_qp.py" %*
goto :end
:py
py -3 "%~dp0infoscraper_qp.py" %*
:end
pause
