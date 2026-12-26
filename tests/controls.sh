#!/bin/bash
# Clicks the real controls, on a screen that only exists in memory.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh

# state WORDS: until the state is this, with the length known.
state() { waits "" " $1 of $length\$"; }
# between LOW HIGH: the time that the player last said.
between() {
  local at=$(last "" | cut -d ' ' -f 1)
  awk -v t="$at" -v low="$1" -v high="$2" 'BEGIN { exit !(t >= low && t <= high) }' || fail "expected $1 to $2 seconds, not $at"
}
# begin FILE LENGTH
begin() { length=$2; start "$1"; state "Playing at volume 100"; }

begin build/tests/long/minute.mp3 60
click $pause;   state "Paused at volume 100"; between 0 5
click 347 198
click $pause;   state "Playing at volume 100"; between 29 31
click 648 198
click 347 198
xdotool key space; state "Paused at volume 100"; between 29 31
click 363 151;  state "Paused at volume 50"
press 363 151
xdotool mousemove --window "$window" 0 151; state "Paused at volume 0"
xdotool mousemove --window "$window" 719 171 mouseup 1; state "Paused at volume 100"
click $stop;    state "Stopped at volume 100"; between 0 0
click $play;    state "Playing at volume 100"; between 0 1
for _ in $(seq 30); do click $pause; done
state "Playing at volume 100"
# Play starts the song again.
click 347 198; click $play; state "Playing at volume 100"; click $pause; state "Paused at volume 100"; between 0 5; click $pause
state "Playing at volume 100"
# Near the end, it finishes by itself.
click 645 198
ends || fail "the player did not end well"

# Jumping to the very end of a song never breaks it.
for file in build/tests/ends/*.mp3; do
  begin "$file" 19
  click 648 198
  ends || fail "$file: jumping to the end gave: $(tail -n 1 $said)"
done

# Holding the space bar down counts once.
begin build/tests/long/minute.mp3 60
xdotool keydown space; sleep 1.5; xdotool keyup space
state "Paused at volume 100"
[ "$(grep -c Paused $said)" = 1 ] || fail "holding the space bar pressed it $(grep -c Paused $said) times"

# The end of a ten hour file is as quick to reach as anywhere else.
begin "build/tests/long/10 hours.mp3" 36018
click 645 198
click $pause;   state "Paused at volume 100"; between 35600 36000

[ $failed = 0 ] && echo "Controls: all tests passed."
exit $failed
