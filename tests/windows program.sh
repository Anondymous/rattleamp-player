#!/bin/bash
# Rattleamp.exe itself, under Wine, with a pretend player and a pretend sound device. Wine is not Windows: this only shows
# that the program starts, talks, plays and ends. Run it when something in windows/ changes.
set -uo pipefail
cd "$(dirname "$0")/.."
command -v wine > /dev/null || { echo "This needs Wine." >&2; exit 1; }
failed=0
fail() { echo "FAILED: $*" >&2; failed=1; }
folder=$PWD/build/tests/wine
mkdir -p $folder/home
x86_64-w64-mingw32-gcc -O2 -Wall -Wextra -o $folder/fake-player.exe "tests/fake player.c" || exit 1
printf '</usr/share/alsa/alsa.conf>\npcm.!default { type file slave.pcm "null" file "%s/heard.raw" format "raw" }\n' $folder > $folder/asound.conf
# try WHAT [quiet]: with a sound device, or without one.
try() {
  OUT=$folder/$1.exe windows/build.sh "-DCHILD=L\"fake-player.exe $1\"" -DQUIET || exit 1
  (cd $folder && timeout 60 env -i HOME=$folder/home PATH="$PATH" WINEDEBUG=-all ALSA_CONFIG_PATH=$folder/${2:-asound.conf} wine $1.exe)
}
rm -f $folder/reports.bin
try plays; code=$?
[ $code = 0 ] || fail "it ended with $code after the player did"
python3 -I - $folder/reports.bin <<'P' || fail "the reports are wrong"
import struct, sys
data = open(sys.argv[1], "rb").read()
reports = [struct.unpack("<4sIQIII", data[at:at + 28]) for at in range(0, len(data) - 27, 28)]
last = reports[-1]
print(f"{len(reports)} reports; the last: jump {last[1]}, heard {last[2]}, gaps {last[3]}, trouble {last[4]}")
sys.exit(not (len(reports) > 30 and all(report[0] == b"RArp" for report in reports) and last[1:4] == (7, 21504, 0) and last[4] == 0))
P
try bad; code=$?; [ $code = 1 ] || fail "after nonsense it ended with $code, not 1"
try nothing; code=$?; [ $code = 1 ] || fail "without a player it ended with $code, not 1"
[ $failed = 0 ] && echo "Windows program: all tests passed."
exit $failed
