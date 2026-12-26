@echo off
rem Builds the Rattle compiler inside WSL, which needs no access to Windows drives.
rem Saves everything it prints in "build log.txt" beside this file, then keeps a copy of the compiler here.
title Rattle compiler build - leave this window open
echo Building the Rattle compiler. This takes several hours.
echo Leave this window open and the PC on. Nothing more will show here until it ends.
wsl bash < "%~dp0build compiler.sh" > "%~dp0build log.txt" 2>&1 || goto failed
wsl --cd ~ -e cat rattleamp-build/source/rattle/build/rattle > "%~dp0rattle" || goto failed
echo Finished. The compiler is saved as "rattle" beside this file.
goto end
:failed
echo It stopped with an error. The details are above or in "build log.txt".
:end
pause
