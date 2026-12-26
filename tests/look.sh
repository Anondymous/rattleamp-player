#!/bin/bash
# What is drawn: keys, spectrum bars, and moving and closing a window that has no frame of its own.
# Give PICTURE=file.png to see the window.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh
for tool in import openbox xprop xterm; do command -v $tool > /dev/null || { echo "The tests need $tool. See README.md." >&2; exit 1; }; done

files=build/tests/look
mkdir -p $files
[ -s $files/tone.mp3 ] || ffmpeg -v error -y -f lavfi -i "sine=f=1000:d=60" -b:a 128k $files/tone.mp3 || exit 1
[ -s $files/silence.mp3 ] || ffmpeg -v error -y -f lavfi -i "anullsrc=d=60" -b:a 128k $files/silence.mp3 || exit 1

# color X Y: of this pixel, as in src/look.rt.
color() { import -silent -window "$window" -crop "1x1+$1+$2" -depth 8 rgb:- | od -An -tu1 | xargs; }
# becomes X Y COLOR WHAT: waits until the pixel is this.
becomes() {
  for _ in $(seq 100); do [ "$(color $1 $2)" = "$3" ] && return; sleep 0.1; done
  fail "$4: the color at $1, $2 is $(color $1 $2), not $3"
}
ink="29 40 24"
stripe="155 168 129"
light="246 237 214"
dark="143 128 97"
# block BAR NUMBER: the middle of one block of the spectrum, both counted from 0.
block() { echo $((28 + 14 * $1 + 5)) $((160 - 6 * $2 - 2)); }

# A tone lights its own bar, and not the ones further away.
start $files/tone.mp3
becomes $(block 8 2) "$ink" "a tone of 1000 hertz"
becomes $(block 2 1) "$stripe" "a low bar during a high tone"
becomes $(block 14 1) "$stripe" "a high bar during a lower tone"
[ -z "${PICTURE:-}" ] || import -silent -window "$window" "$PICTURE"
# Paused, the bars fall, and then nothing is drawn any more.
click $pause; waits "" Paused
becomes $(block 8 0) "$stripe" "the bars when paused"
used() { awk '{ print $14 + $15 }' /proc/$player/stat; }
before=$(used); sleep 3
[ $(($(used) - before)) -lt 15 ] || fail "paused, it used $(($(used) - before)) hundredths of a second in 3 seconds"

# A long title moves on while the song plays, and then stays still, and costs nothing.
long="$files/A very long title that goes on and on and on, far more than fits.mp3"; [ -e "$long" ] || ln $files/tone.mp3 "$long"
title() { import -silent -window "$window" -crop 396x34+300+58 -depth 8 rgb:- | md5sum; }
start "$long"; waits "" Playing; before=$(title); sleep 0.5; [ "$(title)" != "$before" ] || fail "a long title stays still"
click $pause; waits "" Paused; sleep 0.5; before=$(title); from=$(used); sleep 2
[ "$(title)" = "$before" ] || fail "a long title moves while it is paused"
[ $(($(used) - from)) -lt 15 ] || fail "with a long title, it used $(($(used) - from)) hundredths of a second in 2 seconds"
start $files/tone.mp3; click $pause; waits "" Paused

# A key looks pressed while the mouse is on it. Letting go somewhere else does nothing.
becomes 231 234 "$light" "the top of a key"
press $stop;                                                  becomes 231 234 "$dark" "the top of a pressed key"
xdotool mousemove --window "$window" 300 500;                 becomes 231 234 "$light" "the top of a key that was left"
xdotool mouseup 1; sleep 0.3; waits "" Paused

# Silence still shows that it is playing.
start $files/silence.mp3
becomes $(block 8 0) "$ink" "the lowest block in silence"
becomes $(block 14 1) "$stripe" "the second block in silence"

# Even the longest time stays clear of the sign beside it: the strip between them is all one color.
start "build/tests/long/10 hours.mp3"
waits "" ' of 36018$'
click 200 80; waits "" ' left$'
for _ in $(seq 50); do
  colors=$(import -silent -window "$window" -crop 4x56+50+60 -depth 8 rgb:- | od -An -v -tu1 -w3 | sort -u | wc -l)
  [ "$colors" = 1 ] && break; sleep 0.1
done
[ "$colors" = 1 ] || fail "a long time runs into the sign"

# The rest needs a desktop that moves windows and gives them focus.
openbox --sm-disable 2> /dev/null &
desktop=$!
trap 'kill $player $desktop $other $screen 2> /dev/null' EXIT
other=
# A window that opens while the desktop is still starting can wait for it forever.
# It says who it is before it is ready, and what windows there are only after.
until xprop -root _NET_CLIENT_LIST | grep -q 'window id'; do sleep 0.1; done
start $files/tone.mp3
waits "" Playing
place() { xdotool getwindowgeometry --shell "$window" | grep -E '^[XY]=' | xargs; }
# lands X Y WHAT: waits until the window is there.
lands() {
  for _ in $(seq 100); do [ "$(place)" = "X=$1 Y=$2" ] && return; sleep 0.1; done
  fail "$3, the window is at $(place), not $1, $2"
}
xdotool windowmove "$window" 50 40; lands 50 40 "at first"
# Were the display to move it too, it would be somewhere else at the end.
press 100 145; sleep 0.2; xdotool mousemove_relative 100 80 mouseup 1
# A hand takes at least this long for each of these. Faster than that, the desktop can miss the start of a drag.
sleep 0.3; press 300 30; sleep 0.3
xdotool mousemove_relative 100 80
# The desktop can take a moment to take the mouse over. After that, any small move brings the window.
for _ in $(seq 100); do
  [ "$(place)" = "X=150 Y=120" ] && break
  xdotool mousemove_relative 1 0 mousemove_relative -- -1 0
  sleep 0.1
done
xdotool mouseup 1
lands 150 120 "dragged by its display and then its title bar"
waits "" Playing

# One click is enough for a key, even while another window has the focus.
xterm -geometry 10x5-0-0 &
other=$!
until xdotool getactivewindow getwindowpid 2> /dev/null | grep -qx $other; do sleep 0.1; done
click $pause; waits "" Paused
for _ in $(seq 100); do [ "$(xdotool getactivewindow)" = "$window" ] && break; sleep 0.1; done
[ "$(xdotool getactivewindow)" = "$window" ] || fail "a click did not give the window the focus"
click $close
ends || fail "the close key gave an error"

[ $failed = 0 ] && echo "Look: all tests passed."
exit $failed
