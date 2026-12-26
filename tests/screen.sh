# For tests that click: a screen that only exists in memory, and what the player says. Source this.
for tool in Xvfb xdotool; do command -v $tool > /dev/null || { echo "The tests need $tool." >&2; exit 1; }; done
failed=0
fail() { echo "FAILED: $*" >&2; failed=1; }

# Xvfb picks a free screen number and writes it to descriptor 3.
mkdir -p build/tests
exec 3> build/tests/screen || exit 1
# Without -noreset it starts afresh when its last window closes, and a program that starts just then fails.
Xvfb -noreset -displayfd 3 -screen 0 2400x2200x24 2> /dev/null &
screen=$!
player=
trap 'kill $player $screen 2> /dev/null' EXIT
until [ -s build/tests/screen ]; do sleep 0.1; done
export DISPLAY=:$(< build/tests/screen) SDL_VIDEODRIVER=x11 SDL_AUDIODRIVER=dummy RATTLEAMP_TEST=1
said=build/tests/said

# start FILE-OR-FOLDER. Set `program` to run another copy of the player.
start() {
  [ -z "$player" ] || { kill $player; wait $player; } 2> /dev/null
  "${program:-build/rattleamp}" "$1" > $said 2>&1 &
  player=$!
  until grep -q ' at volume ' $said; do kill -0 $player || break; sleep 0.1; done 2> /dev/null
  # The window can take a moment longer to show.
  until window=$(xdotool search --onlyvisible --name '^Rattleamp$' | head -n 1); [ -n "$window" ]; do
    kill -0 $player 2> /dev/null || break
    sleep 0.1
  done
}
# last KIND: the last thing said about the list, the song, or (with "") the state.
last() { grep -a "^${1:-[0-9.]* .* at volume}" $said | tail -n 1; }
# waits KIND PATTERN: until the last thing of this kind matches.
waits() {
  for _ in $(seq 300); do
    last "$1" | grep -Eq -- "$2" && return
    sleep 0.1
  done
  fail "expected ${1:-state} \"$2\", but the player said: $(last "$1")"
}
# ends: until the player stops by itself.
ends() {
  for _ in $(seq ${1:-300}); do kill -0 $player 2> /dev/null || break; sleep 0.1; done
  ! kill -0 $player 2> /dev/null || { fail "the player did not end"; kill $player; }
  wait $player
  code=$?
  player=
  return $code
}
press() { xdotool mousemove --window "$window" "$1" "$2" mousedown 1; }
click() { press "$1" "$2"; xdotool mouseup 1; }
twice() { click "$@"; sleep 0.05; click "$@"; }
# in_sight NAME: the window with this name that can be seen. One that closes is first put past the left edge of the screen.
in_sight() {
  local id
  for id in $(xdotool search --onlyvisible --name "$1" 2> /dev/null); do
    [ "$(xwininfo -id $id 2> /dev/null | awk '/Absolute upper-left X/ { x = $4 } /Width:/ { w = $2 } END { print x + w }')" -gt 0 ] && echo $id
  done
}
# finder: sets `finder` to the window that J opens, once it is there.
finder() {
  waits finder 'Find '
  for _ in $(seq 100); do finder=$(in_sight '^Jump to file$'); [[ $finder =~ ^[0-9]+$ ]] && return; sleep 0.05; done
  fail "no window opened for finding a song"
}
# finds X Y: a click in it.
finds() { xdotool mousemove --window "$finder" "$1" "$2" click 1; }

# These are the middles of the areas in src/look.rt.
previous="43 260"
play="108 260"
pause="173 260"
stop="231 260"
next="289 260"
folder="364 260"
menu="27 25"
close="697 25"
shrink="663 25"
minimize="629 25"
list_switch="676 151"
# row NUMBER: from 1 to 7.
row() { echo 300 $((347 + 38 * $1)); }
# found NUMBER: a row in the window for finding a song, from 1 to 12.
found() { echo 300 $((131 + 38 * $1)); }
queue_key="93 654"
after_key="288 654"
jump_key="490 654"
close_key="644 654"
# plus NUMBER: the "+ Add" at the right end of a row.
plus() { echo 630 $((347 + 38 * $1)); }
