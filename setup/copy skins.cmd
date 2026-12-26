@echo off
setlocal
rem Programs only come from Windows itself, never from the folder that this is in.
set "NoDefaultCurrentDirectoryInExePath=1"
rem Copies skins (.wsz files) into Linux, where Rattleamp finds them. Press K in Rattleamp to
rem choose one. It takes the skins in one folder, not in the folders inside it. The originals stay.
set "FOLDER=%USERPROFILE%\Downloads"
set /p "FOLDER=Folder with the skins (press Enter for %FOLDER%): "
rem Windows puts quotes around a path that was copied from a folder window.
set "FOLDER=%FOLDER:"=%"
if not defined FOLDER (echo No folder was given.& goto failed)
if not exist "%FOLDER%\" (echo There is no such folder.& goto failed)
if not exist "%FOLDER%\*.wsz" (echo There are no .wsz files in that folder.& goto failed)
wsl -d Ubuntu --cd ~ -e mkdir -p skins || goto failed
rem Files that are read-only in Windows would refuse to be replaced here.
wsl -d Ubuntu --cd ~ -e chmod -R u+w skins || goto failed
rem Only these files are copied, and nothing else that is in the folder.
("%SystemRoot%\System32\tar.exe" -c -f - -C "%FOLDER%\." --include "." --include "./*.[wW][sS][zZ]" --exclude "./*/*" . || echo Some files could not be read. They are named above.>&2) | wsl -d Ubuntu --cd ~ -e tar -x -C skins || goto failed
echo.
echo Finished. Rattleamp has this many skins now:
wsl -d Ubuntu --cd ~ -e sh -c "ls skins | wc -l"
pause
exit /b 0
:failed
echo That did not work. What went wrong is shown above.
pause
exit /b 1
