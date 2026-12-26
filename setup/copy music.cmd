@echo off
setlocal
rem Programs only come from Windows itself, never from the folder that this is in.
set "NoDefaultCurrentDirectoryInExePath=1"
rem Copies a folder of music into Linux, where Rattleamp plays it. The original stays as it is.
rem Run it again to add new music, or if it was interrupted. It copies everything each time.
set "FOLDER=%USERPROFILE%\Music"
set /p "FOLDER=Folder to copy (press Enter for %FOLDER%): "
rem Windows puts quotes around a path that was copied from a folder window.
set "FOLDER=%FOLDER:"=%"
if not defined FOLDER (echo No folder was given.& goto failed)
if not exist "%FOLDER%\" (echo There is no such folder.& goto failed)
echo Copying. This can take a while for a lot of music.
wsl -d Ubuntu --cd ~ -e mkdir -p music || goto failed
rem Folders that are read-only in Windows would refuse new songs here.
wsl -d Ubuntu --cd ~ -e chmod -R u+w music || goto failed
("%SystemRoot%\System32\tar.exe" -c -f - -C "%FOLDER%\." . || echo Some files could not be read. They are named above.>&2) | wsl -d Ubuntu --cd ~ -e tar -x -C music || goto failed
echo.
echo Finished. This much is in Rattleamp's music folder now:
wsl -d Ubuntu --cd ~ -e du -sh music
pause
exit /b 0
:failed
echo That did not work. What went wrong is shown above.
pause
exit /b 1
