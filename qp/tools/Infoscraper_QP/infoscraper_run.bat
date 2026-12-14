@echo off
rem Creates the work folders and the copy-back batch files.
chcp 65001 >nul
set PYTHONUTF8=1
where py >nul 2>&1
if %errorlevel%==0 goto :py
python "%~dp0infoscraper_qp.py" --run %*
goto :end
:py
py -3 "%~dp0infoscraper_qp.py" --run %*
:end
pause
