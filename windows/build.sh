#!/bin/bash
# Makes "build/Rattleamp.exe" with mingw-w64 (the package gcc-mingw-w64-x86-64). It needs nothing but Windows itself.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/parts
python3 -I "assets/icon.py" build/parts/rattleamp.ico
x86_64-w64-mingw32-windres -I build/parts windows/rattleamp.rc -O coff -o build/parts/rattleamp.res
x86_64-w64-mingw32-gcc -std=gnu17 -O2 -Wall -Wextra -fstack-protector-strong -Wl,--dynamicbase,--nxcompat,--high-entropy-va -municode -mwindows -static "$@" -o "${OUT:-build/Rattleamp.exe}" \
  windows/{main,letters,ring,wire,turn}.c build/parts/rattleamp.res -lole32 -lavrt
