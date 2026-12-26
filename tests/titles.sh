#!/bin/bash
# The titles from the songs' tags: in the list, on the display and in the search.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh

good=build/tests/good/stereo.mp3
music=build/tests/titles
rm -rf $music
mkdir -p $music/{few,one,many,"band/live"}
key() { xdotool key --delay 0 "$@"; }
open() { start "$1"; xdotool windowfocus --sync "$window"; }
# tagged FILE ARTIST TITLE
tagged() { ffmpeg -v error -y -i $good -c copy -map_metadata -1 -metadata artist="$2" -metadata title="$3" "$1"; }

# The order is that of the file names. Without a title, the file's name stays.
tagged "$music/few/01 aaa.mp3" "Zebra Crossing" "Último Tren"
tagged "$music/few/02 bbb.mp3" "" "Only a Title"
tagged "$music/few/03 ccc.mp3" "Only an Artist" ""
cp build/tests/tags/v1.mp3 "$music/few/04 ddd.mp3"
cp "build/tests/tags/no tag.mp3" "$music/few/05 eee.mp3"
printf 'TAG' > "$music/few/06 fff.mp3"
tagged "$music/few/07 ggg.mp3" "   " $'Two\nLines\e[31m '
open $music/few
waits list '\|1 Zebra Crossing - Último Tren 0:03\|2 Only a Title 0:03\|3 03 ccc 0:03\|4 Old Artist - Old Title 0:03\|5 05 eee 0:03\|6 06 fff -:--\|7 Two Lines \[31m 0:03$'
waits song '^song 1 of 7: Zebra Crossing - Último Tren$'

# The search finds a song by its title, its artist, its file's name, or a mix.
key j; finder
xdotool type --delay 0 "TREN zebra 01"; waits finder '^finder \(1 of [0-9]*\) \|Find [^|]*\|1 Zebra Crossing - Último Tren '
key ctrl+BackSpace
xdotool type --delay 0 "ddd";   waits finder '^finder \(1 of [0-9]*\) \|Find ddd\|4 Old Artist - Old Title '

# A song in a folder inside keeps telling which.
tagged "$music/band/live/x.mp3" "Somebody" "Something"
open $music/band
waits list 'Play everything'
click $(row 1);                 waits list '\|1 Somebody - Something · live '
key j; finder
xdotool type --delay 0 "live thing"; waits finder '^finder \(1 of [0-9]*\)'

# A decoder that has been taken over can send anything. Whatever is not two proper names counts as none.
fake=$(mktemp -d)
trap 'kill $player $screen 2> /dev/null; rm -rf "$fake"' EXIT
cp build/*.ttf "$fake/"
cp build/rattleamp "$fake/rattleamp"
real=$PWD/build/rattleamp-decoder
# decoder COMMAND: what the fake one does when asked for tags.
decoder() {
  printf '#!/bin/bash\n[ $1 = tags ] || exec "%s" $1\n%s\n' "$real" "$1" > "$fake/rattleamp-decoder"
  chmod +x "$fake/rattleamp-decoder"
}
tagged $music/one/plain.mp3 "Real" "Title"
wrong() {
  decoder "$2"
  program="$fake/rattleamp" open $music/one
  # The length comes from another run, and is there long after the names would be.
  waits list '\|1 plain 0:03$'
  sleep 0.5
  last list | grep -q '|1 plain 0:03$' || fail "$1: $(last list)"
  kill -0 $player 2> /dev/null || fail "$1: the player ended"
}
wrong "too short" "printf A; head -c 510 /dev/zero"
wrong "too long" "printf A; head -c 512 /dev/zero"
wrong "far too long" "exec yes"
wrong "not text" "printf '\\xff\\xfe'; head -c 510 /dev/zero"
wrong "half a letter" "printf 'A\\xc3'; head -c 510 /dev/zero"
wrong "failed" "printf A; head -c 511 /dev/zero; exit 1"
wrong "nothing to see" "printf '\\xe2\\x80\\x8b \\xef\\xbb\\xbf'; head -c 505 /dev/zero"
wrong "only spaces" "printf '  '; head -c 510 /dev/zero"
wrong "never ends" "printf A; head -c 511 /dev/zero; exec sleep 60"
for _ in $(seq 100); do [ -z "$(pgrep -P $player)" ] && break; sleep 0.1; done
[ -z "$(pgrep -P $player)" ] || fail "a decoder that never ends is still there"
# Names that fill all the room there is.
decoder "yes é | tr -d '\\n' | head -c 254; printf '\\0\\0'; yes 日 | tr -d '\\n' | head -c 255; printf '\\0'"
program="$fake/rattleamp" open $music/one
waits list "\|1 $(printf '日%.0s' $(seq 85)) - $(printf 'é%.0s' $(seq 127)) "

# An artist that isn't text is left out, and the title stays.
decoder "printf A; head -c 255 /dev/zero; printf '\\xff'; head -c 255 /dev/zero"
program="$fake/rattleamp" open $music/one
waits list '\|1 A 0:03$'

# A title that comes while the search is open adds its song, and the chosen one stays chosen.
decoder "until [ -e '$fake/go' ]; do sleep 0.05; done; exec '$real' tags"
program="$fake/rattleamp" open $music/few
key j; finder
key Down Down;                  xdotool type --delay 0 "e"
waits finder '^finder \(1 of [0-9]*\) \|Find e\|5 05 eee '
touch "$fake/go"
waits finder '^finder \(5 of [0-9]*\) \|Find e\|1 [^|]*\|2 [^|]*\|4 [^|]*\|5 05 eee [^|]*\|7 [^|]*$'
key Return;                     waits song '^song 5 '

# More songs than fit: the chosen one stays on its row while others are added above it.
tagged $music/tagged.mp3 "Some Band" "Some Title"
mkdir $music/{more,other}
for n in $(seq 100 199); do ln $music/tagged.mp3 "$music/more/$n.mp3"; done
for n in 110 120 130 140 150 160 170 180 190; do mv "$music/more/$n.mp3" "$music/more/$n some.mp3"; done
rm "$fake/go"
program="$fake/rattleamp" open $music/more
key j; finder
xdotool type --delay 0 "some";  waits finder '^finder \(9 of [0-9]*\)'
key Down Down Down Down Down Down Down
waits finder '\|81 180 some [^|]*<'
touch "$fake/go"
waits finder '^finder \(100 of [0-9]*\).*\|80 Some Band - Some Title [^|]*\|81 Some Band - Some Title [^|]*<'

# The titles of the songs on screen come first, also after scrolling, and before those of all the rest.
decoder "echo >> '$fake/starts'; sleep 0.3; exec '$real' tags"
program="$fake/rattleamp" open $music/more
xdotool mousemove --window "$window" 300 500
for _ in $(seq 40); do xdotool click 5; done
waits list '\|94 .*\|100 Some Band - Some Title '
[ "$(wc -l < "$fake/starts")" -lt 90 ] || fail "$(wc -l < "$fake/starts") songs were looked at before the ones on screen"

# Another folder starts afresh, even with titles of the first still on their way.
tagged "$music/other/a.mp3" "Other" "Song"
mkdir -p $music/top/{1,2}
for n in $(seq 40); do ln $music/tagged.mp3 "$music/top/1/$n.mp3"; done
mv $music/other/a.mp3 $music/top/2/
program="$fake/rattleamp" open $music/top
click $(row 2);                 waits list 'Play the 40 songs here'
click $(row 2);                 waits song '^song 1 of 40'
click $folder;                  waits list 'Up one folder'
click $(row 1);                 waits list '\| 2 '
click $(row 3);                 waits list 'Play the 1 song here'
click $(row 2);                 waits song '^song 1 of 1: Other - Song$'
sleep 1; kill -0 $player 2> /dev/null || fail "the player ended after opening another folder"

# 5000 songs get their titles in seconds, and the player keeps listening meanwhile.
for n in $(seq 5000); do ln $music/tagged.mp3 "$music/many/$n.mp3"; done
begun=$(date +%s%N)
open $music/many
key j; finder
xdotool type --delay 0 "some 4321"; waits finder '^finder \(1 of [0-9]*\).*\|4321 Some Band - Some Title '
took=$((($(date +%s%N) - begun) / 1000000))
echo "5000 titles took $took ms."
[ $took -lt 12000 ] || fail "finding 5000 titles took $took ms"

[ $failed = 0 ] && echo "Titles: all tests passed."
exit $failed
