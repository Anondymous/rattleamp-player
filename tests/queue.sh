#!/bin/bash
# The queue, playing a folder with the folders inside it, and the time that is left.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh

good=build/tests/good/stereo.mp3
minute=build/tests/long/minute.mp3
music=build/tests/queue
rm -rf $music
# Without a delay, a key pressed twice can count as held down.
key() { xdotool key --delay 40 "$@"; }
open() { start "$1"; xdotool windowfocus --sync "$window"; }
played() { grep -a '^song' $said | cut -d ' ' -f 2 | xargs; }
# count N: until this many songs have been on.
count() {
  for _ in $(seq 200); do [ "$(played | wc -w)" -ge $1 ] && return; sleep 0.05; done
  fail "expected $1 songs, but these were on: $(played)"
}
queue() { xdotool mousemove --window "$window" "$1" "$2" click 3; }

mkdir -p $music/six
for n in 1 2 3 4 5 6; do ln $minute $music/six/$n.mp3; done
open $music/six
# A right click puts a song in the queue, or takes it out.
queue $(row 5);                 waits list '\|5 5 \[1\] '
queue $(row 2);                 waits list '\|2 2 \[2\] .*\|5 5 \[1\] '
queue $(row 4);                 waits list '\|2 2 \[2\] .*\|4 4 \[3\] .*\|5 5 \[1\] '
queue $(row 5);                 waits list '\|2 2 \[1\] .*\|4 4 \[2\] .*\|5 5 1:00'
queue $(row 7);                 sleep 0.3; waits list '\|2 2 \[1\] .*\|4 4 \[2\] .*\|5 5 1:00'
# They come first, one by one. Then the list goes on after the last of them.
key b;                          waits song '^song 2 '; waits list '\|2 2 1:00.*\|4 4 \[1\] '
key b;                          waits song '^song 4 '; waits list '\|4 4 1:00'
key b;                          waits song '^song 5 '
# From the search, with Shift and Enter, and with a right click. The search stays open.
key j; finder
xdotool type --delay 0 "3";     waits finder 'Find 3\|3 '
key shift+Return;               waits finder 'Find 3\|3 3 \[1\] '
key BackSpace;                  waits finder 'Find \|1 '
xdotool mousemove --window "$finder" $(found 6) click 3; waits finder '\|6 6 \[2\] <'
xdotool mousemove --window "$finder" $(found 8) click 3; key Escape; waits list '\|3 3 \[1\] .*\|6 6 \[2\] '
# Picking a queued song plays it now, and only now.
twice $(row 6);                 waits song '^song 6 '; waits list '\|3 3 \[1\] .*\|\*?6 6 1:00'

# With Q: a click and Q for one song after another. Again takes it out, and several go in the list's order.
open $music/six
key q;                          waits list '^list \(Click a song to select it\)'
click $(row 4); key q;          waits list '\|\*4 4 \[1\] '
click $(row 2); key q;          waits list '\|\*2 2 \[2\] .*\|4 4 \[1\] '
click $(row 4); key q;          waits list '\|2 2 \[1\] .*\|\*4 4 1:00'
xdotool keydown shift; click $(row 6); xdotool keyup shift; key q; waits list '\|2 2 \[1\] .*\|\*4 4 \[2\] .*\|\*5 5 \[3\] .*\|\*6 6 \[4\] '
key q;                          waits list '\|2 2 \[1\] .*\|\*4 4 1:00\|\*5 5 1:00\|\*6 6 1:00'
key x; waits "" ' Playing '; key b; waits song '^song 2 '

# With shuffle on, the queue still comes first, and no song comes twice.
mkdir $music/dozen
for n in $(seq 12); do ln $minute $music/dozen/$n.mp3; done
open $music/dozen
key s;                          waits "" ' shuffle$'
queue $(row 3); queue $(row 6); waits list '\|3 3 \[1\] .*\|6 6 \[2\] '
key x;                          waits "" ' Playing '
key b;                          waits song '^song 3 '
key b;                          waits song '^song 6 '
for n in $(seq 4 12); do key b; count $n; done
[ "$(played | tr ' ' '\n' | sort -n | xargs)" = "$(seq -s ' ' 12)" ] || fail "shuffle with a queue gave: $(played)"
key b;                          sleep 0.3; [ "$(played | wc -w)" = 12 ] || fail "a song came twice: $(played)"

# A right click on the folders does nothing to the songs behind them. A new list empties the queue.
open $music/six
queue $(row 2);                 waits list '\|2 2 \[1\] '
click $folder;                  waits list 'Play the 6 songs here'
queue $(row 1); queue $(row 2); click $folder
waits list '^list [^|]*\|1 1 1:00\|2 2 \[1\] 1:00\|3 3 1:00\|'
click $folder;                  waits list 'Play the 6 songs here'
click $(row 1);                 waits list '^list [^|]*\|1 1 1:00\|2 2 1:00\|'
# It holds 99 songs at most.
mkdir $music/hundred
for n in $(seq 105); do ln $minute $music/hundred/$n.mp3; done
open $music/hundred
key j; finder
for _ in $(seq 102); do key shift+Return Down; done
waits finder '\|99 99 \[99\].*\|100 100 +\|.*\|103 103 '
key Escape; waits finder '^finder$'; key ctrl+a q; waits list '^list \(The queue is full\)'

# The time that is left. It stays that way from song to song.
open $music/six
waits list '\|6 6 1:00$'
key x;                          waits "" ' of 60$'
click 200 80;                  waits "" ' of 60 left$'
key b;                          waits song '^song 2 '; waits "" ' of 60 left$'
grep -a ' at volume ' $said | sed '1,/ left$/d' | grep -qv ' left$' && fail "the clock went back to the time that has passed"
click 200 80;                  waits "" ' of 60$'

# A folder with everything inside it: its own songs first, then each folder in turn.
deep=$music/deep
mkdir -p "$deep/B side/Disc 2" "$deep/A side" $deep/empty/inside "$deep/.hidden"
for song in "$deep/z own" "$deep/B side/one" "$deep/B side/Disc 2/two" "$deep/A side/three" "$deep/.hidden/no"; do ln $minute "$song.mp3"; done
# Links are not followed, not even one that leads back up.
ln -s .. "$deep/A side/up"
open $deep
click $folder;                  waits list '\|> Play everything, with the folders inside '
click $(row 2);                 waits list '^list \(4 songs, 4:00\) \|1 z own 1:00\|2 three · A side 1:00\|3 one · B side 1:00\|4 two · B side / Disc 2 1:00$'
waits song '^song 1 of 4: z own$'
key b;                          waits song '^song 2 of 4: three$'
# The search looks at the folders too.
key j; finder; xdotool type --delay 0 "disc"; waits finder '^finder \(1 of 4\) \|Find disc\|4 two '; key Escape
click $folder
# Without any music, it says so and stays.
click $(row 5);                 waits list '^list \(empty\)'
click $(row 2);                 waits list '^list \(empty\) .*\|> There is no music in these folders '
waits song '^song 2 of 4: three$'

# Too much: folders inside folders without end, and more songs than fit.
far=$music/far
mkdir -p "$far/$(printf 'x/%.0s' $(seq 40))"
ln $good "$far/x/x/near.mp3"
ln $good "$far/$(printf 'x/%.0s' $(seq 40))far.mp3"
open $far
click $(row 1);                 waits list '^list \(First 1 song'
rm "$far/x/x/near.mp3"
click $folder;                  waits list 'Play everything'
click $(row 1);                 waits list 'Found no music, but there is too much'
mkdir $music/wide
for d in $(seq 1100); do mkdir $music/wide/$d; ln $good $music/wide/$d/1.mp3; done
open $music/wide
click $(row 1);                 waits list '^list \(First 1000 songs'
mkdir $music/many
for d in 1 2 3; do mkdir $music/many/$d; for n in $(seq 2000); do ln $good $music/many/$d/$n.mp3; done; done
open $music/many
click $(row 1);                 waits list '^list \(First 5000 songs'

[ $failed = 0 ] && echo "Queue: all tests passed."
exit $failed
