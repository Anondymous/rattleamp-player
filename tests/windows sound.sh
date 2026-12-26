#!/bin/bash
# Sound that Rattleamp.exe plays, with a stand-in for that program (tests/stand-in.c).
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh

folder=build/tests/windows
rm -rf $folder
mkdir -p $folder/{rates,home}
music=build/tests/gapless
minute=build/tests/long/minute.mp3
[ -d $music/live ] || { echo "tests/gapless.sh has to run first." >&2; exit 1; }
flags=(-std=gnu11 -O2 -Wall -Wextra -Werror tests/stand-in.c windows/{ring,wire,turn,letters}.c -lpthread)
gcc "${flags[@]}" -o $folder/stand-in && gcc -fsanitize=thread "${flags[@]}" -o $folder/stand-in-threads || exit 1
mkfifo $folder/messages $folder/reports
key() { xdotool key --delay 40 "$@"; }
other=
trap 'kill $player $other $screen 2> /dev/null' EXIT

# begin MUSIC [TROUBLE]: both programs, joined as wsl.exe joins them. `kind` picks another stand-in.
begin() {
  finish
  : > $said
  "$folder/${kind:-stand-in}" $folder/played $folder/notes ${2:-} < $folder/messages > $folder/reports 2> $folder/errors &
  other=$!
  SDL_AUDIODRIVER=none build/rattleamp --windows-sound "$1" 4> $folder/messages 3< $folder/reports > $said 2>&1 &
  player=$!
  until grep -q ' at volume ' $said; do kill -0 $player 2> /dev/null || break; sleep 0.1; done
  until window=$(xdotool search --onlyvisible --name '^Rattleamp$' | head -n 1); [ -n "$window" ]; do kill -0 $player 2> /dev/null || break; sleep 0.1; done
  xdotool windowfocus --sync "$window"
}
# Ends the player. The stand-in then has to end by itself.
finish() {
  [ -z "$player" ] || { kill $player; wait $player; } 2> /dev/null
  player=
  [ -z "$other" ] || { for _ in $(seq 100); do kill -0 $other 2> /dev/null || break; sleep 0.1; done; }
  [ -z "$other" ] || ! kill -0 $other 2> /dev/null || { fail "the stand-in did not end with the player"; kill -9 $other; }
  other=
}
notes() { grep -c "$1" $folder/notes; }
notices() { for _ in $(seq 60); do grep -qE "$1" $folder/notes && return; sleep 0.1; done; fail "the stand-in was not told \"$1\": $(xargs < $folder/notes)"; }

# Four pieces in a row are heard without a gap, sample for sample.
begin $music/live
waits list '4 songs, 0:0'; key e; waits even ' off$'
key x; waits "" ' Playing '; waits "" ' Finished '
grep -aq '^0 gaps' $said || fail "gaps: $(grep -a gaps $said)"
finish
python3 -I "tests/cut sound.py" compare $music $folder/played 1234 || fail "the sound that arrived is not the four pieces"
[ "$(tail -n 1 $folder/notes)" = ended ] || fail "the stand-in ended otherwise: $(tail -n 1 $folder/notes)"

# The volume and the balance are Windows' own, and change nothing in the sound.
begin $minute
notices '^start [0-9]+ at 44100'; notices '^volume 32768 32768'
key Down; notices '^volume 26542 26542'; key shift+Left; notices '^volume 26542 21499'
key Up shift+Right; notices '^volume 32768 32768'
# Pausing holds the clock, and going on doesn't jump.
key c; waits "" ' Paused '; notices '^pause'; at=$(last "" | cut -d ' ' -f 1); sleep 1; key Right; waits "" ' Paused '; key Left
sleep 0.3; key c; notices '^go on'
# Each jump is a new start, and the clock goes on from there.
key Right Right; waits "" ' Playing '; sleep 0.5; key c; waits "" '^1[0-9]\.[0-9] Paused'
key v; waits "" '^0.0 Stopped'; key x; waits "" ' Playing '; key c; waits "" '^0\.[0-9] Paused'
# How it goes is with what there is to know about the song.
key x; waits "" ' Playing '; key alt+3; waits list 'About this song'; key Next; waits list 'Sound: through Windows, no gaps so far'; key Escape
finish
[ "$(notes '^jump')" -ge 5 ] || fail "there were only $(notes '^jump') jumps"

# Nothing of before a jump is heard after it: stopped and started again, the song is heard from its beginning.
begin $music/live
waits list '4 songs, 0:0'; key e; waits even ' off$'
key x; waits "" ' Playing '; sleep 1; key v; waits "" ' Stopped'; key x; waits "" ' Playing '; sleep 1
finish
python3 -I "tests/cut sound.py" after $music $folder/played "$(grep '^jump' $folder/notes | tail -n 1 | cut -d ' ' -f 3)" || fail "sound from before the jump"

# A player that stood still for a while goes on, and doesn't blame Windows.
begin $minute
key x; waits "" ' Playing '; kill -STOP $player; sleep 12; kill -CONT $player; sleep 1; key c; waits "" '^[1-9][0-9]*\.[0-9] Paused'
finish

# Another rate is another start.
ffmpeg -v error -y -f lavfi -i "sine=f=500:r=22050:d=1.5" $folder/rates/2.mp3 < /dev/null; ffmpeg -v error -y -f lavfi -i "sine=f=700:r=44100:d=1.5" $folder/rates/1.mp3 < /dev/null
begin $folder/rates
waits list '2 songs, 0:0'; key x; waits song '^song 2 '; waits "" ' Finished '; notices 'at 44100'; notices 'at 22050'

# The threads don't get in each other's way.
kind=stand-in-threads begin $minute
key x; waits "" ' Playing '; key Right c c Right Down Up v x; sleep 1
finish
[ -s $folder/errors ] && fail "the thread checker: $(head -n 5 $folder/errors)"

# What can go wrong. The window stays, and says what it is.
export RATTLEAMP_STAYS=1
goes_wrong() {
  begin $minute $1
  waits "" "$2"
  kill -0 $player 2> /dev/null || fail "$1: the player ended"
  key Down; waits "" ' at volume 90 '
}
goes_wrong stuck "Windows has stopped playing the sound"
goes_wrong mark "Can't understand Windows"
goes_wrong toomuch "lost count"
goes_wrong none "no speakers or headphones"
begin $minute pulled
for _ in $(seq 40); do grep -q '^pulled' $folder/notes && break; sleep 0.1; done
notices '^pulled'; sleep 1; key c; waits "" '^[2-9]\.[0-9] Paused'
begin $minute
waits "" ' Playing '; kill -9 $other; wait $other 2> /dev/null; other=
waits "" "Windows' part of Rattleamp has ended"
kill -0 $player || fail "the player ended with Windows' part"
finish
unset RATTLEAMP_STAYS

# The decoder, which reads files that nobody trusts, gets neither of the two files.
begin $minute
key x; waits "" ' Playing '
seen=0
for one in $(pgrep -P $player); do
  seen=1
  for file in /proc/$one/fd/*; do
    case $(readlink "$file") in */messages|*/reports) fail "the decoder has $(readlink "$file")" ;; esac
  done
done
[ $seen = 1 ] || fail "no decoder was running to look at"
finish

# Without Rattleamp.exe, it says so and ends.
build/rattleamp --windows-sound $minute 3<&- 4>&- > $said 2>&1 && fail "it started without Rattleamp.exe"
grep -q "Only Rattleamp.exe" $said || fail "without Rattleamp.exe: $(cat $said)"

[ $failed = 0 ] && echo "Windows sound: all tests passed."
exit $failed
