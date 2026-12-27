#!/bin/bash
# Builds Rattleamp and puts everything that the Windows PC needs in "build/for Windows".
set -euo pipefail
cd "$(dirname "$0")"
# Which build this is, such as "Rattleamp build 34, 2026-12-26". It goes into the zip and its name.
build=$(cat setup/build.txt)
[[ $build =~ ^Rattleamp\ build\ [0-9]+,\ 20[0-9]{2}-[0-9]{2}-[0-9]{2}$ ]] || { echo "setup/build.txt doesn't say which build this is." >&2; exit 1; }
zip="build/${build/,/}.zip"
./build.sh
windows/build.sh
cp setup/start build/start
out="build/for Windows"
rm -rf "$out"
mkdir -p "$out"
cp LICENSE "build/rattleamp license.txt"
cp "assets/font license.txt" build/
cp vendor/minimp3/LICENSE "build/minimp3 license.txt"
# puff's license is the comment at its top.
sed '/\*\//q' vendor/puff/puff.h > "build/puff license.txt"
# Rattle's own library is part of the program.
rattle=$(realpath -m "${RATTLE:-$HOME/rattleamp-build/source/rattle}")
cp "$rattle/../LICENSE" "build/rattle license.txt"
cp "$rattle/NOTICE" "build/rattle notice.txt"
(cd build && tar --owner=0 --group=0 -cf "for Windows/rattleamp.tar" rattleamp rattleamp-decoder start plain.wsz *.ttf *license.txt "rattle notice.txt")
cp build/Rattleamp.exe "$out/"
sed 's/$/\r/' LICENSE > "$out/license.txt"
sed 's/$/\r/' setup/build.txt > "$out/build.txt"
# Windows only reads these reliably with its own line endings.
for script in "install.cmd" "copy music.cmd" "copy skins.cmd"; do sed 's/\r*$/\r/' "setup/$script" > "$out/$script"; done
echo "Packed in $out:"
ls -l "$out"
x86_64-w64-mingw32-gcc --version | head -n 1
sha256sum "$out/Rattleamp.exe" "$out/rattleamp.tar"
# The same files as one download.
rm -f build/Rattleamp*.zip
python3 -m zipfile -c "$zip" "$out"/*
sha256sum "$zip"
