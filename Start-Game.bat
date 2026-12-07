@echo off
setlocal
pushd "%~dp0" || exit /b 1
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Start-Game.ps1" %*
set "ARCHIPLAY_EXIT=%ERRORLEVEL%"
popd
pause
exit /b %ARCHIPLAY_EXIT%
