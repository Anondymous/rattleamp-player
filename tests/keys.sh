#!/bin/bash
# The keys, shuffle, repeat and the search.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh

good=build/tests/good/stereo.mp3
bad=build/tests/damaged/text.mp3
minute=build/tests/long/minute.mp3
music=build/tests/keys
rm -rf $music
mkdir -p $music/{short,mixed,bad,tiny,many}
key() { xdotool key --delay 0 "$@"; }
# open FOLDER: starts the player and gives it the keyboard.
open() { start "$1"; xdotool windowfocus --sync "$window"; }
# played: the numbers of the songs that were on, in order.
played() { grep -a '^song' $said | cut -d ' ' -f 2 | xargs; }
# count N: until this many songs have been on.
count() {
  for _ in $(seq 200); do [ "$(played | wc -w)" -ge $1 ] && return; sleep 0.05; done
  fail "expected $1 songs, but these were on: $(played)"
}
# exactly SECONDS STATE: until it is there, to a tenth of a second.
exactly() { waits "" "^$1 $2 "; }

for name in "Blue Harbor - Night Train" "Blue Harbor - Low Tide" "Émile Zed - Café (Live)" "Red Kite - Zxcvb" "Red Kite - Tide Table"; do ln $minute "$music/mixed/$name.mp3"; done
# In the list: 1 Low Tide, 2 Night Train, 3 Tide Table, 4 Zxcvb, 5 Émile.

# Left and right go exactly 5 seconds, and never past the beginning.
open $music/mixed
key Left;                       waits "" '^0.0 Stopped '
key x;                          waits "" ' Playing .* of 60$'
key v x c;                      waits "" ' Paused '
key Left;                       exactly 0.0 Paused
for _ in 1 2 3; do key Right; done
exactly 15.0 Paused
key Left;                       exactly 10.0 Paused
for _ in $(seq 40); do key Right; done
exactly 60.0 Paused
for _ in $(seq 40); do key Left; done
exactly 0.0 Paused
# Past the end, the next song plays.
key c;                          waits "" ' Playing '
for _ in $(seq 13); do key Right; done
waits song '^song 2 of 5'

# Z X C V B, and the volume, which stops at both ends.
key b;                          waits song '^song 3 '; waits "" ' Playing '
key z;                          waits song '^song 2 '; waits "" ' Playing '
key c;                          waits "" ' Paused '
key c;                          waits "" ' Playing '
key c;                          waits "" ' Paused '
key x;                          waits "" ' Playing '
key v;                          waits "" '^0.0 Stopped '
key c;                          sleep 0.3; waits "" '^0.0 Stopped '
key Down;                       waits "" ' at volume 90 '
for _ in $(seq 12); do key Down; done
waits "" ' at volume 0 '
for _ in $(seq 12); do key Up; done
waits "" ' at volume 100 '

# The search has a window of its own. The J that opens it isn't typed, and letters no longer control the player.
key j; finder;                  waits finder '^finder \(5 of 5\) \|Find \|1 Blue Harbor - Low Tide .*\|5 Émile'
xdotool type --delay 0 "zxcvb"; waits finder '^finder \(1 of 5\) \|Find zxcvb\|4 Red Kite - Zxcvb  <$'
waits "" '^0.0 Stopped at volume 100 '
key ctrl+BackSpace;             waits finder '\|Find \|1 '
# Words in any order, in capitals or not, and parts of words.
xdotool type --delay 0 "TIDE blu"; waits finder '^finder \(1 of 5\) \|Find TIDE blu\|1 '
key BackSpace BackSpace BackSpace; waits finder '^finder \(2 of 5\) \|Find TIDE \|1 [^|]*\|3 [^|]*$'
key Down Return;                waits song '^song 3 '; waits "" ' Playing '; waits finder '^finder$'
key j; finder
xdotool type --delay 0 "nothing like it"; waits finder '^finder \(0 of 5\) \|Find nothing like it$'
key Return shift+Return ctrl+Return alt+m Down Up; finds $(found 2); finds $jump_key; sleep 0.3
waits finder '^finder \(0 of 5\) \|Find nothing like it$'
key Escape;                     waits finder '^finder$'
# A click chooses a song, and a double click plays it. Two songs, one after the other, are no double click.
key j; finder; finds $(found 1); finds $(found 5); waits finder '\|5 [^|]* <$'; waits song '^song 3 '
sleep 0.6; finds $(found 5);    sleep 0.2; waits song '^song 3 '; waits finder '\|5 [^|]* <$'
sleep 0.6; finds $(found 5); finds $(found 5); waits song '^song 5 '; waits finder '^finder$'
# Its keys: the queue, moving a song to after the one that is on, playing it, and closing. All but the last two stay open.
key j; finder; finds $(found 2); finds $queue_key; waits finder '^finder \(5 of 5\) Number 1 in the queue.*\|2 Blue Harbor - Night Train \[1\] <'
waits list '\|2 Blue Harbor - Night Train \[1\] '
finds $queue_key;               waits finder '^finder [^|]* Out of the queue'
finds $(found 5); finds $after_key; waits finder '^finder [^|]* That is the current song'
finds $(found 1); finds $after_key; waits finder '^finder [^|]* Moved after the current song.*\|4 Émile [^|]*\|5 Blue Harbor - Low Tide  <$'
waits song '^song 4 of 5'; waits list '\|\*4 Émile .*\|5 Blue Harbor - Low Tide '
xdotool mousemove --window "$finder" $jump_key mousedown 1 mousemove --window "$finder" 300 400 mouseup 1; sleep 0.2; waits finder 'Find '
finds $jump_key;                waits song '^song 5 of 5: Blue Harbor - Low Tide'; waits finder '^finder$'
key j; finder; finds $close_key; waits finder '^finder$'
key j; finder; finds $close;    waits finder '^finder$'
# The same with Alt, or with Enter. Neither types a letter.
key j; finder; key Home; finds $(found 1); key alt+q; waits finder 'Number 1 in the queue\|Find \|'; key alt+q; waits finder ' Out of the queue\|Find \|'
finds $(found 2); key alt+m;    waits finder ' Moved after the current song\|Find \|'; waits song '^song 4 of 5'
key alt+c;                      waits finder '^finder$'
key j; finder; finds $(found 1); key ctrl+Return; waits finder ' Moved after the current song\|Find \|'; waits song '^song 3 of 5'
key alt+j;                      waits song '^song 4 of 5'; waits finder '^finder$'
key ctrl+shift+1;               waits list '\|1 Blue Harbor - Low Tide .*\|5 Émile'
# Letters are always typed, also after a click on a song.
key j; finder; finds $(found 2); key t; waits finder '\|Find t\|'; finds $(found 1); key q; waits finder '^finder \(0 of 5\) \|Find tq$'
key BackSpace BackSpace;        waits finder '^finder \(5 of 5\) \|Find \|'; key Escape; waits finder '^finder$'
# Enter highlights the song in the playlist, and no other.
key ctrl+a; key j; finder; xdotool type --delay 0 zxcvb; key Return; waits finder '^finder$'; waits list '\|3 [^|]*\|\*4 Red Kite - Zxcvb '
key ctrl+shift+1;               waits list '\|1 Blue Harbor - Low Tide .*\|5 Émile'
# The J that opens it types nothing, also if it is let go a little later. A question in the list closes it, and gets the answer.
xdotool keydown j; sleep 0.3; xdotool keyup j; finder; waits finder '^finder \(5 of 5\) \|Find \|'
xdotool windowmove --sync "$finder" 0 0
click 651 684; click 651 596;   waits finder '^finder$'; waits list '\|Find $|\|Find \|'; xdotool type --delay 40 my; waits list '\|Find my'; key Escape
# A click elsewhere in between makes two clicks on a song no double click.
key v; before=$(last song); click $(row 2); click $stop; click $(row 2); sleep 0.3; waits "" ' Stopped '; [ "$(last song)" = "$before" ] || fail "clicks with another in between played a song"
# More than fits is left out.
key j; finder
xdotool type --delay 0 "$(printf 'a%.0s' $(seq 60))"; waits finder "Find a{40}$"
key Escape;                     waits finder '^finder$'
# The folders stay as they are behind it.
click $folder;                  waits list 'Play the 5 songs here'
key j; finder; key Escape;      waits finder '^finder$'; waits list 'Play the 5 songs here'
click $folder;                  waits list '^list \(5 songs, '

# One click selects a song in the list, and two play it. Neither does with another song in between.
open $music/mixed
click $(row 2);                 waits list '\|\*2 '; click $(row 3); waits list '\|2 .*\|\*3 '; click $(row 2); waits list '\|\*2 '; sleep 0.3
waits "" ' Stopped '; waits song '^song 1 '
sleep 0.6; twice $(row 4);      waits song '^song 4 '; waits "" ' Playing '
# The wheel turns the volume once the player was clicked last, and scrolls once the list was.
for n in $(seq 30); do ln $minute $music/many/$n.mp3 2> /dev/null; done
open $music/many
wheel() { xdotool mousemove --window "$window" $1 $2 click --repeat $4 --delay 20 $3; }
wheel 300 500 5 1;              waits list '\|4 4 '; waits "" ' at volume 100 '
click $(row 2); wheel 300 100 5 1; waits list '\|7 7 '; waits "" ' at volume 100 '
click 500 140; wheel 300 500 5 3; waits "" ' at volume 85 '; waits list '\|7 7 '
wheel 300 500 4 5;              waits "" ' at volume 100 '
wheel 300 100 5 30;             waits "" ' at volume 0 '
click $(row 2); wheel 300 100 4 3; waits list '\|1 1 '; waits "" ' at volume 0 '
# Page Down keeps one row of the page before. The volume stays.
key Home;                       waits list '\|1 1 .*\|7 7 '; key Next; waits list '\) \|7 7 .*\|13 13 '; key Next; waits list '\) \|13 13 '
key Prior;                      waits list '\) \|7 7 '; key End; waits list '\) \|24 24 .*\|30 30 [^|]*$'
key Next;                       sleep 0.2; waits list '\) \|24 24 '; key Home Prior; waits list '\) \|1 1 '; waits "" ' at volume 0 '
key j; finder; key End;         waits finder '\|30 30  <$'; key Prior; waits finder '\|18 18  <'; key Home; waits finder '\|1 1  <'; key Escape; waits finder '^finder$'
# What the eject key opens is there to be scrolled.
for n in $(seq 12); do mkdir -p "$music/many/folder $n"; done
click $folder;                  waits list 'folder 1 '; wheel 300 500 5 1; waits list '^list [^|]*\| folder [23] '; waits "" ' at volume 0 '
rm -r $music/many; mkdir $music/many

# Shuffle: each song once, in another order, and Previous goes back the way it came.
for n in $(seq 40); do ln $good $music/short/$n.mp3; done
open $music/short
key s;                          waits "" ' shuffle$'
key x;                          waits "" ' Playing .* shuffle$'
for n in $(seq 39); do key b; count $((n + 1)); done
order=$(played)
[ "$(tr ' ' '\n' <<< "$order" | sort -n | xargs)" = "$(seq -s ' ' 40)" ] || fail "shuffled songs: $order"
[ "$order" != "$(seq -s ' ' 40)" ] || fail "shuffle did not mix"
key b;                          sleep 0.3; [ "$(played)" = "$order" ] || fail "after the last shuffled song came another"
key z;                          waits song "^song $(cut -d ' ' -f 39 <<< "$order") "
key z;                          waits song "^song $(cut -d ' ' -f 38 <<< "$order") "
# A song that is picked is not played again. (These songs are too long to end by themselves here.)
mkdir $music/long
for n in $(seq 12); do ln $minute $music/long/$n.mp3; done
open $music/long
key s x; count 1; key b; count 2; key b; count 3
heard=$(played)
for row in 1 2 3 4; do [[ " $heard " = *" $row "* ]] || break; done
click $(row 1)
xdotool mousemove --window "$window" 300 500 click --repeat 5 4
twice $(row $row); count 4
[ "$(played | cut -d ' ' -f 4)" = $row ] || fail "song $row was picked, but these were on: $(played)"
for n in $(seq 5 12); do key b; count $n; done
[ "$(played | tr ' ' '\n' | sort -n | xargs)" = "$(seq -s ' ' 12)" ] || fail "with a picked song, shuffle gave: $(played)"
# With shuffle on, a song moved to after the current one still plays next.
open $music/long
key s x; count 1; key j; finder; xdotool type --delay 0 7; key ctrl+Return Escape; waits finder '^finder$'
case $(played) in 7) ;; *) key b; waits song '^song [0-9]* of 12: 7$' ;; esac
# Turned off, it goes on down the list from here.
open $music/long
key s x; count 1; key b; count 2; twice $(row 1); sleep 0.3
xdotool mousemove --window "$window" 300 500 click --repeat 5 4
twice $(row 3);                 waits song '^song 3 '
key s;                          waits "" ' of 60$'
key b;                          waits song '^song 4 '

# Repeat goes from the last song to the first, and with Previous the other way.
open $music/mixed
key r;                          waits "" ' repeat$'
key z;                          waits song '^song 5 '
key b;                          waits song '^song 1 '
# A list in which nothing plays is tried once, not for ever.
for n in 1 2 3 4; do cp $bad $music/bad/$n.mp3; done
open $music/bad
key r b
ends && fail "a list of damaged songs should end the test with an error"
# (The song after a key press can fail before it is even reported.)
[ "$(played | wc -w)" -le 5 ] || fail "damaged songs on repeat: $(played)"
[ "$(last list | grep -o Damaged | wc -l)" = 4 ] || fail "not all were tried: $(last list)"
# The same for songs that are over at once.
head -c 1000 $good > $music/tiny/1.mp3; head -c 1000 $good > $music/tiny/2.mp3
open $music/tiny
key r x
ends || fail "very short songs on repeat: $(tail -n 2 $said)"

# One song on repeat starts again, also when it was only jumped through.
mkdir $music/one; ln $minute $music/one/1.mp3
open $music/one
key r x;                        waits "" ' Playing .* of 60 repeat$'
key c;                          waits "" ' Paused '
for _ in $(seq 13); do key Right; done
exactly 60.0 Paused
key c;                          waits "" ' Playing .* repeat$'; sleep 0.5
key c;                          waits "" '^0.[0-9] Paused .* repeat$'

# Holding Right past the end of a song stops at the start of the next one.
open $music/long
key x;                          waits "" ' Playing .* of 60$'
xdotool keydown Right; sleep 3; xdotool keyup Right
waits song '^song 2 '; waits "" ' Playing '

# A jump lands exactly, and its sound is right from the first moment.
ffmpeg -v error -y -f lavfi -i "anoisesrc=d=30:c=pink:r=44100:a=0.3:seed=7" -ac 2 -b:a 192k $music/noise.mp3 || exit 1
SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=$music/heard.raw start $music/noise.mp3
xdotool windowfocus --sync "$window"
# As the decoder gave it, not as loud as other songs.
key e;                          waits even ' off$'
waits "" ' of 30$'
key c;                          waits "" ' Paused '
for _ in 1 2 3 4 5 6 7; do key Left; done
exactly 0.0 Paused
for _ in 1 2 3 4; do key Right; done
exactly 20.0 Paused
sleep 0.3
key c;                          waits "" ' Playing '
sleep 1
kill $player; wait $player 2> /dev/null; player=
build/rattleamp-decoder sound < $music/noise.mp3 > $music/whole.raw
python3 -I - $music/whole.raw $music/heard.raw <<'E' || fail "a jump to 20 seconds did not land there exactly"
import sys
whole, heard = (open(name, "rb").read() for name in sys.argv[1:])
trim = int.from_bytes(whole[12:16], "little")
# The song itself starts after what the encoder and any decoder add.
at = 16 + (20 * 44100 + (trim >> 12 & 4095) + 529) * 4
found = heard.find(whole[at:at + 40000])
# Nothing from just before it may be heard.
sys.exit(found < 0 or heard[found - 400:found] == whole[at - 400:at])
E

# Holding an arrow down does not start a decoder for each step.
fake="$music/fake"
mkdir "$fake"
cp build/rattleamp build/*.ttf "$fake/"
printf '#!/bin/bash\n[ $1 = sound ] && echo >> "%s"\nexec "%s" $1\n' "$PWD/$fake/starts" "$PWD/build/rattleamp-decoder" > "$fake/rattleamp-decoder"
chmod +x "$fake/rattleamp-decoder"
program="$fake/rattleamp" open $music/mixed
key x;                          waits "" ' Playing .* of 60$'
key c;                          waits "" ' Paused '
begun=$(date +%s%N)
for _ in $(seq 50); do key Right Left; done
key Right Right
took=$((($(date +%s%N) - begun) / 1000000))
sleep 0.5
[ "$(wc -l < "$fake/starts")" -le $((took / 100 + 5)) ] || fail "$(wc -l < "$fake/starts") decoders started in $took ms"

# If the index has another sound rate than the song, there is no jumping around in it.
ffmpeg -v error -y -f lavfi -i "sine=f=300:r=22050:d=20" $music/other.mp3 || exit 1
printf '#!/bin/bash\n[ $1 = index ] && exec "%s" index < "%s"\nexec "%s" $1\n' "$PWD/build/rattleamp-decoder" "$PWD/$music/other.mp3" "$PWD/build/rattleamp-decoder" > "$fake/rattleamp-decoder"
program="$fake/rattleamp" open $music/one
waits list '\|1 1 0:20'
key x;                          waits "" ' Playing '
key c Right;                    waits "" '^0.[0-9] Paused .* of \?$'

# 5000 songs: the search keeps up with typing.
for n in $(seq 5000); do ln $good "$music/many/Some Band Or Other - Song Number $n of a Long Long Night.mp3"; done
open $music/many
key j; finder
begun=$(date +%s%N)
xdotool type --delay 0 "number 4321"; waits finder '^finder \(1 of 5000\).*Number 4321 '
took=$((($(date +%s%N) - begun) / 1000000))
[ $took -lt 5000 ] || fail "searching 5000 songs took $took ms"

[ $failed = 0 ] && echo "Keys: all tests passed."
exit $failed
