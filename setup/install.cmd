@echo off
setlocal
rem Programs only come from Windows itself, never from the folder that this is in.
set "NoDefaultCurrentDirectoryInExePath=1"
rem Installs or updates Rattleamp inside Linux, puts the small program that plays its sound in your own program folder,
rem and makes a shortcut on the desktop. It reads only files beside this one, and gives Linux no access to Windows.
set "FOLDER=%LOCALAPPDATA%\Rattleamp"
if not exist "%~dp0Rattleamp.exe" (echo Can't find Rattleamp.exe beside this file.& goto failed)
if not exist "%~dp0build.txt" (echo Can't find build.txt beside this file.& goto failed)
if not exist "%FOLDER%" mkdir "%FOLDER%" || goto failed
rem Windows refuses to open a program for changes while it runs. This changes nothing in it.
if exist "%FOLDER%\Rattleamp.exe" ((call ) 2>nul >>"%FOLDER%\Rattleamp.exe" || (echo Close Rattleamp first, and then run this again.& goto failed))
copy /y "%~dp0Rattleamp.exe" "%FOLDER%\Rattleamp.new" >nul || goto failed

rem If this fails, what is needed may still be there, so it goes on.
wsl -d Ubuntu -u root apt-get update
wsl -d Ubuntu -u root apt-get install -y libsdl2-2.0-0 libsdl2-ttf-2.0-0 || goto failed
rem The old version stays until the new one is complete.
wsl -d Ubuntu --cd ~ -e rm -rf rattleamp-app.new || goto failed
wsl -d Ubuntu --cd ~ -e mkdir -p rattleamp-app.new music skins || goto failed
wsl -d Ubuntu --cd ~ -e tar -x -C rattleamp-app.new < "%~dp0rattleamp.tar" || goto failed
wsl -d Ubuntu --cd ~ -e rm -rf rattleamp-app || goto failed
wsl -d Ubuntu --cd ~ -e mv rattleamp-app.new rattleamp-app || goto failed
move /y "%FOLDER%\Rattleamp.new" "%FOLDER%\Rattleamp.exe" >nul || goto failed
rem This says which build is installed. The program doesn't need it.
copy /y "%~dp0build.txt" "%FOLDER%\build.txt" >nul

powershell -NoProfile -Command "$ErrorActionPreference = 'Stop'; $s = (New-Object -ComObject WScript.Shell).CreateShortcut([Environment]::GetFolderPath('Desktop') + '\Rattleamp.lnk'); $s.TargetPath = $env:FOLDER + '\Rattleamp.exe'; $s.Arguments = ''; $s.WorkingDirectory = $env:FOLDER; $s.Save()" || goto failed
echo.
echo Installed:
type "%~dp0build.txt"
echo Start it with the Rattleamp shortcut on your desktop.
echo If Windows says that it protected your PC, click "More info" and "Run anyway". That is because the program has no
echo paid signature. It should ask only once.
echo To put music in it, run "copy music.cmd". For skins, run "copy skins.cmd".
pause
exit /b 0
:failed
echo That did not work. What went wrong is shown above.
pause
exit /b 1
