@echo off
cd /d "%~dp0"
SET GIT="C:\Program Files\Git\bin\git.exe"

echo Pushing master branch to GitHub...
%GIT% push -u origin master
echo.
echo === Done! ===
pause
