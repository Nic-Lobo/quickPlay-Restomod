@echo off
rem QuickPlay tool: searches the selected game on Google (opens the browser).
rem Tool dialog: Supports Parameters on, parameters: "%%GAMENAME%%" "%%SYSTEM%%" "<extra words>"
rem   game and system  : "%%GAMENAME%%" "%%SYSTEM%%"
rem   system only      : "" "%%SYSTEM%%"
rem   with extra words : "%%GAMENAME%%" "%%SYSTEM%%" "moby"  (added at the end of the search)
rem PowerShell drops empty arguments, so only arguments with a value are passed.
set ARGS=
if not "%~1"=="" set ARGS=-Name "%~1"
if not "%~2"=="" set ARGS=%ARGS% -System "%~2"
if not "%~3"=="" set ARGS=%ARGS% -Extra "%~3"
if not defined ARGS exit /b 1
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0websearch.ps1" %ARGS%
