@echo off
setlocal
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Run-Tests.ps1" %*
set "result=%ERRORLEVEL%"
echo.
echo Test runner exit code: %result%
pause
exit /b %result%
