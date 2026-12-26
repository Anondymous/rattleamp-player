#!/bin/bash
# Balance, even volume, and the wave.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh

rm -rf build/tests/sound
mkdir -p build/tests/sound
music=build/tests/sound
heard=$music/heard.raw
key() { xdotool key --delay 40 "$@"; }
# make FILE SOUND SECONDS: a stereo song from FFmpeg's formula for a sound.
make() { ffmpeg -v error -y -f lavfi -i "$2" -t "$3" -ac 2 -b:a 192k "$music/$1.mp3" || exit 1; }
make loud "aevalsrc='0.9*sin(2*PI*200*t)*(0.8+0.2*sin(t))|0.5*sin(2*PI*330*t)':s=44100" 12
make quiet "aevalsrc='0.01*sin(2*PI*500*t)':s=44100" 6
make click "aevalsrc='0.01*sin(2*PI*500*t)+0.95*between(t,3,3.01)*sin(2*PI*900*t)':s=44100" 6
ffmpeg -v error -y -f lavfi -i "aevalsrc='0.01*sin(2*PI*500*t)':s=8000:d=660" -b:a 8k $music/long.mp3 || exit 1

# open FILE: plays it, with what the speakers get in a file.
open() {
  SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=$heard start "$music/$1.mp3"
  xdotool windowfocus --sync "$window"
  waits "" ' Playing '
}
quit() { kill $player; wait $player 2> /dev/null; player=; }
# gain: what the song is multiplied by.
gain() { last even | cut -d ' ' -f 2; }
# between LOW VALUE HIGH
between() { awk -v l="$1" -v v="$2" -v h="$3" 'BEGIN { exit !(v >= l && v <= h) }'; }
# decode FILE: its whole sound.
decode() { build/rattleamp-decoder sound < "$music/$1.mp3" > $music/decoded; }

# Balance: the near side stays as it is, and the far side gets quieter on the same curve as the volume.
start $music; xdotool windowfocus --sync "$window"
waits list 'loud'
key shift+Right;                waits balance ' 10$'
key shift+Left shift+Left;      waits balance ' -10$'
for _ in $(seq 12); do key shift+Left; done
waits balance ' -100$'
# mixed KEYS LEFT RIGHT: plays "loud" with these keys pressed first, and compares all of it.
mixed() {
  mkdir -p $music/one; ln -f $music/loud.mp3 $music/one/
  SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=$heard start $music/one; xdotool windowfocus --sync "$window"
  waits list '1 song'
  key $1; sleep 0.3
  key x; ends 200 || fail "$1: the player ended with an error"
  decode loud
  local own; own=$(gain); [ "$own" = off ] && own=1
  python3 -I tests/heard.py $music/decoded $heard "$(awk -v g=$own -v f=$2 'BEGIN { print g * f }')" "$(awk -v g=$own -v f=$3 'BEGIN { print g * f }')" || fail "$1: not what the speakers should get"
}
mixed "e" 1 1
mixed "e $(printf 'shift+Right %.0s' $(seq 10))" 0 1
mixed "e shift+Right shift+Right shift+Right" 0.49 1
mixed "e shift+Left shift+Left shift+Left shift+Right" 1 0.64
mixed "shift+Left Down" 0.81 0.6561

# Even volume. A loud song is turned down to -18, and a quiet one up, but only by 12 decibels, and never so
# much that its highest sample is cut off. What is too long to measure is never turned up.
open loud; waits even ' 0\.'
level=$(build/rattleamp-decoder loudness < $music/loud.mp3 | od -An -td4 -N4 | xargs)
between -0.02 "$(awk -v g="$(gain)" -v l="$level" 'BEGIN { print l / 100 + 20 * log(g) / log(10) + 18 }')" 0.02 || fail "loudness $level is multiplied by $(gain)"
# Switched while it plays, it changes at once, and back to the same.
before=$(gain)
key e;                          waits even ' off$'
key e;                          waits even " $before\$"
# A jump keeps it.
key Right; sleep 0.5;           waits even " $before\$"
quit
open quiet;                     waits even ' 3\.98107[0-9]$'; quit
open click;                     waits even '^even 1\.[0-9]*$'; quit
open long;                      waits even ' 1\.000000$'; quit

# From one song to the next without a gap. After a silent end the next song gets its own number, even if there
# was hardly time to measure it. And a piece that is too short to measure says nothing about the next one.
mkdir $music/{late,tiny}
ffmpeg -v error -y -f lavfi -i "aevalsrc='0.9*sin(2*PI*200*t)*lt(t,28)':s=44100" -t 30 -ac 2 -b:a 192k $music/late/1.mp3 || exit 1
ffmpeg -v error -y -f lavfi -i "aevalsrc='0.01*sin(2*PI*500*t)':s=44100" -t 240 -ac 2 -b:a 192k $music/late/2.mp3 || exit 1
ffmpeg -v error -y -f lavfi -i "aevalsrc='0.9*sin(2*PI*200*t)':s=44100" -t 0.3 -ac 2 -b:a 192k $music/tiny/1.mp3 || exit 1
cp $music/loud.mp3 $music/tiny/2.mp3
start $music/late; xdotool windowfocus --sync "$window"
waits list '2 songs, 4:'; key x; waits "" ' of 30$'
click 660 198;                  waits song '^song 2 '; waits even ' 3\.98107[0-9]$'
start $music/tiny; xdotool windowfocus --sync "$window"
waits list '2 songs, 0:'; key x; waits song '^song 2 '; waits even " $before\$"
quit

# Nothing is heard until it is measured, and it all goes on well if that never happens.
fake=$(mktemp -d)
trap 'kill $player $screen 2> /dev/null; rm -rf "$fake"' EXIT
cp build/*.ttf build/plain.wsz build/rattleamp "$fake/"
# answers COMMAND: this is what measures the songs now.
answers() {
  printf '#!/bin/bash\n[ $1 = loudness ] || exec "%s" $1\n%s\n' "$PWD/build/rattleamp-decoder" "$1" > "$fake/new"
  chmod +x "$fake/new"; mv "$fake/new" "$fake/rattleamp-decoder"
}
answers 'exec sleep 60'
program="$fake/rattleamp" open loud
sleep 1.5
last | grep -q '^0.0 Playing' && ! grep -qa '^even' $said || fail "it did not wait: $(last), $(last even)"
waits even ' 0\.500000$'
grep -qa '0.0 Playing' $said;   ends 200 || fail "not measured: $(tail -n 2 $said)"
grep -qa '^0 gaps' $said || fail "not measured: $(grep -a gaps $said)"
# A helper that was taken over sends too little, too much, or numbers that can't be.
for bytes in '\1\2\3' '\0\0\0\0\0\0\0\0\1\0\0\0\0' '\xa7\xe4\xff\xff\0\0\0\0\1\0\0\0' '\xe9\3\0\0\0\0\0\0\1\0\0\0' \
  '\0\0\0\0\1\x80\0\0\1\0\0\0' '\0\0\0\0\0\0\0\0\2\0\0\0' '\0\0\0\x80\xff\xff\xff\xff\xff\xff\xff\xff'; do
  answers "printf '$bytes'"
  program="$fake/rattleamp" open quiet; waits even ' 0\.500000$'
done
# The most extreme answers that can be.
answers "printf '\\xa9\\xe4\\xff\\xff\\0\\0\\0\\0\\1\\0\\0\\0'"; program="$fake/rattleamp" open loud; waits even ' 3\.98107[0-9]$'; key shift+Left; sleep 1; kill -0 $player || fail "a full-scale song turned up stopped the player"
answers "printf '\\xe8\\3\\0\\0\\0\\x80\\0\\0\\1\\0\\0\\0'"; program="$fake/rattleamp" open loud; waits even ' 0\.0630[0-9]*$'
rm -rf "$fake"

# The wave. A click on the bars shows it, the next click shows nothing, and the next the bars again.
# colors X Y W H: how many different ones are there.
colors() { import -window "$window" -crop "$3x$4+$1+$2" +repage -format %k info:; }
open loud;                      waits even ' 0\.'
click 140 140;                  waits shape '^shape wave [0-9]+ to [0-9]+ from [0-9]+$'
sleep 0.5
read -r _ _ top _ bottom _ first <<< "$(last shape)"
[ "$top" -lt 70 ] && [ "$bottom" -gt 194 ] || fail "a loud song makes a wave from $top to $bottom"
# It always starts where the sound goes up through the middle, so it stands still.
for _ in $(seq 10); do
  sleep 0.1
  first=$(last shape); first=${first##* }
  [ $first -gt 105 ] && [ $first -le 136 ] || fail "the wave starts at $first"
done
# Its edge is smooth.
[ "$(colors 28 124 232 36)" -gt 10 ] || fail "the wave has only $(colors 28 124 232 36) colors"
key c;                          waits shape '^shape wave 132 to 132 from 132$'; sleep 0.2
[ "$(colors 28 124 232 14)" = 1 ] || fail "there is something above a silent wave"
[ "$(colors 100 124 1 36)" -ge 2 ] || fail "a silent wave has no line"
click 140 140;                  waits shape '^shape off$'; sleep 0.2
[ "$(colors 28 124 232 36)" = 1 ] || fail "there is something where nothing should be"
click 140 140;                  waits shape '^shape bars$'
quit
# The slowest rate has the fewest samples to show.
open long;                      waits even ' 1\.'
click 140 140;                  waits shape '^shape wave 1[0-9]* to 1[0-9]* '
sleep 0.5; read -r _ _ top _ bottom _ <<< "$(last shape)"
[ "$top" -lt "$bottom" ] || fail "a quiet song makes no wave: $(last shape)"

[ $failed = 0 ] && echo "Sound: all tests passed."
exit $failed
