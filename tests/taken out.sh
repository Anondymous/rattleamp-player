#!/bin/bash
# What is done to the list never changes the sound: a song that is taken out of it while it is on goes on to its end, and
# then what took its place follows.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh

music="build/tests/taken out"
rm -rf "$music"
mkdir -p "$music"/{short,long,more,home}
export HOME="$PWD/$music/home"
for n in 1 2 3 4; do ln build/tests/good/stereo.mp3 "$music/short/x$n.mp3"; done # 3 seconds each
for n in a b c d e; do ln build/tests/long/minute.mp3 "$music/long/$n.mp3"; done
ln build/tests/good/stereo.mp3 "$music/more/y1.mp3"; ln build/tests/good/stereo.mp3 "$music/more/y2.mp3"
key() { xdotool key --delay 40 "$@"; }
open() { start "$music/$1"; xdotool windowfocus --sync "$window"; waits list ' songs, '; }
with() { xdotool keydown $1; click $(row $2); xdotool keyup $1; }
export RATTLEAMP_STAYS=1

# In the middle: what took its place follows. No row is lit meanwhile, and the title has no number.
open short; twice $(row 2);     waits "" ' Playing '; waits song '^song 2 of 4: x2'
key Delete;                     waits song '^song - of 3: x2'; waits headline '^headline x2 \(0:03\)'; waits lit '^lit -$'; waits "" ' Playing '
waits song '^song 2 of 3: x3';  waits lit '^lit 2$'; waits song '^song 3 of 3: x4'
# The last one: nothing follows, and play is where the list is.
open short; twice $(row 4);     waits "" ' Playing '; key Delete; waits song '^song - of 3: x4'; waits "" ' Stopped '; waits song '^song 3 of 3: x3'; key x; waits "" ' Playing '
# With repeat, the first one follows it. So do songs that are added meanwhile, without.
open short; key r; twice $(row 4); waits "" ' Playing '; key Delete; waits song '^song 1 of 3: x1'; waits "" ' Playing '
# All of them, also with repeat: it ends, and then there is nothing. Songs that come while it is on follow it.
open short; key x; waits "" ' Playing '; key ctrl+n; waits list '^list \(0 songs'; waits song '^song - of 0: x1'; waits "" ' Playing '
waits "" ' Stopped '; waits song '^song : Nothing loaded'; waits headline '^headline Nothing loaded$'
key x v b z Left c space Return Down ctrl+v ctrl+j; sleep 0.3; kill -0 $player || fail "it ended with an empty list"
open short; key r x; waits "" ' Playing '; key ctrl+n; waits "" ' Stopped '

# The keys go on working on it.
open long; twice $(row 3);      waits "" ' Playing at volume 100 of 60'; key Delete; waits song '^song - of 4: c'
key Right Right c;              waits "" '^1[0-9]\.[0-9] Paused '; waits song '^song - of 4: c'
key ctrl+j; xdotool type --delay 0 30; key Return; waits "" '^30\.0 Paused '; key alt+3; waits list 'File: c.mp3'; key Escape
key x; waits "" ' Playing '; key x c; waits "" '^0\.[0-9] Paused '; waits song '^song - of 4: c'
key b;                          waits song '^song 3 of 4: d'; waits "" ' Playing '
key Escape; twice $(row 3); key Delete; waits song '^song - of 3: d'; key z; waits song '^song 2 of 3: b'
key End; twice $(row 3); key Delete; waits song '^song - of 2: e'; sleep 0.2; key b; sleep 0.3; waits song '^song - of 2: e'; key z; waits song '^song 2 of 2: b'; waits "" ' Playing '
twice $(row 1); key Delete; waits song '^song - of 1: a'; key z; sleep 0.3; waits song '^song - of 1: a'
key v; waits "" ' Stopped '; waits song '^song 1 of 1: b'; key x; waits "" ' Playing '; waits song '^song 1 of 1: b'
# Removed before its sound has even started, and with a key right after.
for then in space x c; do open long; press $(row 2); xdotool mouseup 1 mousedown 1 mouseup 1 key Delete key $then; waits song '^song - of 4: b'; sleep 0.3; waits song '^song - of 4: b'; done

# Stopping after this song goes by the song that is on, before and after it is taken out.
open short; key x; waits "" ' Playing '; key ctrl+v; click $(row 1); key Delete; waits "" ' Stopped '; waits song '^song 1 of 3: x2'; sleep 0.5; waits "" ' Stopped '
key x; waits "" ' Playing '; click $(row 1); key Delete ctrl+v; waits "" ' Stopped '; waits song '^song 1 of 2: x3'

# Stopped by hand, that is done with, and doesn't go over to the next song.
open short; key x; waits "" ' Playing '; key ctrl+v; click $(row 1); key Delete v; waits "" ' Stopped '; waits list '\|1 x2 0:03'; key x; waits song '^song 2 of 3: x3'; waits "" ' Playing '

# The queue goes first, then what took its place. A song that is moved after the current one comes before that.
open short; key x; waits "" ' Playing '; click $(row 4); key q; click $(row 1); key Delete; waits song '^song 3 of 3: x4'
open short; key x; waits "" ' Playing '; click $(row 1); key Delete; key j; finder; key 4; waits finder '\(1 of 3\)'; key ctrl+Return Escape; waits list '\|1 x4 .*\|2 x2 .*\|3 x3 '
waits song '^song 1 of 3: x4'; waits song '^song 2 of 3: x2'

# Shuffled: each of the others comes once, whatever is toggled meanwhile, and the removed one never again.
open short; key s x; waits "" ' Playing '; click $(row 1); key Delete s s ctrl+r; waits song '^song - of 3: x1'
for _ in $(seq 150); do [ "$(last "" | grep -c Finished)" = 1 ] && break; sleep 0.1; done
heard=$(grep -a '^song' $said | sed 's/.*: //' | uniq | sort | uniq -c | awk '{ print $2 "x" $1 }' | xargs)
[ "$heard" = "x1x1 x2x1 x3x1 x4x1" ] || fail "with shuffle these played: $heard"

# One that breaks while it is on, and is in no list: what took its place plays, and no row is marked. Then with an empty list.
fake=$music/fake; mkdir -p "$fake"
cp build/rattleamp build/*.ttf build/*.wsz "$fake/" 2> /dev/null
printf '#!/bin/bash\nif [ "$1" = sound ] && [ ! -e "%s/broke" ]; then touch "%s/broke"; "%s/build/rattleamp-decoder" "$@" | head -c 300000; exit 1; fi\nexec "%s/build/rattleamp-decoder" "$@"\n' "$PWD/$fake" "$PWD/$fake" "$PWD" "$PWD" > "$fake/rattleamp-decoder"; chmod +x "$fake/rattleamp-decoder"
for what in Delete ctrl+n; do
  rm -f "$fake/broke"; program="$fake/rattleamp" open long
  key x; waits "" ' Playing '; click $(row 1); key $what
  if [ $what = Delete ]; then waits song '^song 1 of 4: b'; waits "" ' Playing '; last list | grep -q Damaged && fail "a song that didn't break is marked: $(last list)"
  else for _ in $(seq 50); do last "" | grep -q Playing || break; sleep 0.1; done; waits song '^song : Nothing loaded'; last "" | grep -q Playing && fail "it still plays"; fi
  kill -0 $player || fail "$what: the player ended"
done

[ $failed = 0 ] && echo "Taken out: all tests passed."
exit $failed
