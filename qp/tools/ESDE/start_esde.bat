@echo off
rem QuickPlay tool: starts ES-DE directly in the system of the selected game.
rem Tool dialog: Supports Parameters on, parameter: "%%SYSTEM%%"
rem The QuickPlay system is translated to the ES-DE short name with
rem the central table tools\system_mapping.csv (columns QP_name / ES_name).
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0start_esde.ps1" -System "%~1"
