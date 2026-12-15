@echo off
setlocal
cd /d "%~dp0"
if not defined QTDIR set "QTDIR=%CD%\build\qt"
set "PATH=%QTDIR%\bin;%PATH%"
start "" "build\living\TABLETKA.exe"
