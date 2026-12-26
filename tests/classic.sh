#!/bin/bash
# The player with a Winamp skin on: every part in its place, what clicks do, changing skins, and skins
# that can't be read. In the test skin each part has a flat color of its own (see make skins.py).
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh
command -v import > /dev/null || { echo "The tests need import. See README.md." >&2; exit 1; }

export HOME=$PWD/build/tests/home
music=build/tests/classic
rm -rf $music "$HOME"
mkdir -p $music "$HOME/skins"
cp build/tests/skins/{flat,"only main","no balance","bad huge","bad text","other sizes","more digits","no knobs"}.wsz "$HOME/skins/"
cp build/tests/skins/stored.wsz "$HOME/skins/zipped.ZIP"
echo hello > "$HOME/skins/readme.txt"
ln -s flat.wsz "$HOME/skins/link.wsz"
for n in $(seq 40); do ln build/tests/long/minute.mp3 "$music/Song $n.mp3"; done
# Without a pause, the same key twice counts as holding it down.
key() { xdotool key --delay 40 "$@"; }
scale=3
find_window() {
  until window=$(xdotool search --onlyvisible --name '^Rattleamp$' | head -n 1); [ -n "$window" ]; do
    kill -0 $player 2> /dev/null || { fail "the player did not start: $(tail -n 1 $said)"; return; }
    sleep 0.1
  done
  xdotool windowfocus --sync "$window"
}
# with SKIN [MUSIC]: starts the player with a skin on.
with() {
  [ -z "$player" ] || { kill $player; wait $player; } 2> /dev/null
  "${program:-build/rattleamp}" --skin "$1" "${2:-$music}" > $said 2>&1 &
  player=$!
  waits look "^look $1( at|:)"
  find_window
}
# spot X Y: a place in the skin's own pixels, on the screen.
spot() { echo $(($1 * scale + scale / 2)) $(($2 * scale + scale / 2)); }
color() { import -silent -window "$window" -crop "1x1+$1+$2" -depth 8 rgb:- 2> /dev/null | od -An -tu1 | xargs; }
of() { grep "^$1 " build/tests/skins/colors.txt | cut -d ' ' -f 2-; }
# shows X Y PART: until this part of the skin is there.
shows() {
  local at=$(spot $1 $2) want=${4:-$(of $3)}
  for _ in $(seq 60); do [ "$(color $at)" = "$want" ] && return; sleep 0.05; done
  fail "$3 at $1, $2: the color is $(color $at), not $want"
}

with flat
waits look '^look flat at 825x1044$'
# The keys that ADD, REM, SEL, MISC and LIST open have pictures too, and so does the bar beside them.
stack() { # KEY LEFT ITEMS...: from the lowest up.
  local key=$1 left=$2 y=318 one; shift 2
  click $(spot $((left + 10)) 326)
  shows $((left - 2)) 326 stack_${key}_bar
  for one in "$@"; do
    shows $((left + 2)) $((y + 2)) stack_${key}_$one
    xdotool mousemove --window "$window" $(spot $((left + 10)) $((y + 9))); shows $((left + 2)) $((y + 2)) stack_${key}_${one}_down
    y=$((y - 18))
  done
  shows $((left - 2)) $((y + 20)) stack_${key}_bar
  key Escape; waits popup '^popup$'
}
stack add 14 file dir; stack rem 43 file crop all misc; stack sel 72 all none invert; stack misc 101 options info sort; stack list 231 load save new
shows 1 1 title_bar;      shows 100 13 title_bar;   shows 7 4 menu;          shows 245 4 minimize;    shows 265 4 close
shows 12 23 side;         shows 30 32 is_stopped;   shows 5 60 background;   shows 220 42 mono;       shows 240 42 stereo
shows 108 58 volume_27;   shows 160 60 volume_knob; shows 178 58 balance_0;  shows 195 60 balance_knob
shows 220 59 equalizer_lit;   shows 243 59 list_lit;    shows 17 73 track;       shows 263 81 track
shows 17 89 previous;     shows 40 89 play;         shows 63 89 pause;       shows 86 89 stop;        shows 109 89 next
shows 137 90 eject;       shows 165 90 shuffle;     shows 212 90 repeat
shows 1 117 list_top_left; shows 26 117 list_top;   shows 86 130 list_top;   shows 88 117 list_title; shows 186 130 list_title
shows 188 117 list_top;   shows 249 130 list_top;   shows 251 117 list_top_right
shows 1 137 list_left;    shows 1 309 list_left;    shows 256 137 list_right; shows 256 309 list_right; shows 261 137 list_knob
shows 1 311 list_bottom_left; shows 126 311 list_bottom_right; shows 274 347 list_bottom_right
shows 245 300 background "4 5 60"
# Each pixel of the skin is an even block of 3 by 3: the edge between two parts is sharp.
[ "$(color 47 280)/$(color 48 280)" = "$(of background)/$(of previous)" ] || fail "the left edge of the first key is not sharp"
# "1. SONG 1 (1:00)": the letters come from the skin.
waits list '\|12 Song 12 1:00'
shows 112 28 letter_1_1;  shows 117 28 letter_1_11; shows 122 28 letter_0_30; shows 127 28 letter_0_18

# Playing: the clock, the signs, the numbers and the spectrum.
click $(spot 45 95);                           waits "" ' Playing .* of 60$'
shows 30 32 is_playing;   shows 25 32 working;      shows 240 42 stereo_lit; shows 220 42 mono
shows 49 27 digit_0;      shows 61 27 digit_0;      shows 79 27 digit_0
shows 112 44 letter_1_1;  shows 117 44 letter_1_2;  shows 122 44 letter_1_8 # 128 kbps
shows 157 44 letter_1_4;  shows 162 44 letter_1_4                           # 44 kHz
shows 24 43 "the dots" "10 254 1"; shows 25 43 "between the dots" "0 255 0"
shows 25 58 "the lowest block, under a peak" "230 232 23"
shows 14 144 "the background of the song that is on" "4 5 60"
# The wave: silence goes through the middle, in the first of its colors. Its dots stay.
click $(spot 40 50);                           waits shape '^shape wave '
key c;                                         waits shape '^shape wave 8 to 8 from 8$'
shows 24 51 "a silent wave" "180 237 18";      shows 99 51 "its end" "180 237 18"
shows 26 43 "the dots" "10 254 1";             shows 25 50 "above the wave" "0 255 0"
key c;                                         waits shape '^shape wave [0-7] to [0-9]+ '
click $(spot 40 50);                           waits shape '^shape off$'
shows 24 43 background; shows 60 51 background
click $(spot 40 50);                           waits shape '^shape bars$'
# Balance. Near the middle it snaps to it. While it is held, the title says what it is.
click $(spot 214 63);                          waits balance ' 100$'
shows 178 58 balance_27;  shows 203 60 balance_knob; shows 198 60 balance_27
click $(spot 180 63);                          waits balance ' -100$'
shows 178 60 balance_knob
click $(spot 196 63);                          waits balance ' 0$'
click $(spot 199 63);                          waits balance ' 25$'
press $(spot 198 63);                          waits balance ' 0$'
shows 112 28 letter_0_1;  shows 117 28 letter_0_0 # "BA"
xdotool mousemove --window "$window" $(spot 260 200); waits balance ' 100$'
xdotool mouseup 1;                             shows 112 28 letter_1_1
key e;                                         waits even ' off$'
shows 220 59 equalizer
click $(spot 230 63);                          waits even ' [0-9.]*$'
shows 220 59 equalizer_lit
press $(spot 140 63);                          shows 112 28 letter_0_21 # "VO"
xdotool mouseup 1; key Up Up Up Up Up;         waits "" ' volume 100 '
click $(spot 196 63);                          waits balance ' 0$'
key b;                                         waits song '^song 2 '
sleep 1; click $(spot 45 95); sleep 0.2; key c;  waits "" '^0.[0-9] Paused' # It started again.
key c;                                         waits "" ' Playing '

# Every key shows that it is pressed, and does what it should.
press $(spot 70 95);      shows 63 89 pause_down;   xdotool mouseup 1;       waits "" ' Paused '
shows 30 32 is_paused;    shows 63 89 pause
# The paused clock blinks: gone for a second, and then back.
shows 49 27 background;   shows 49 27 digit_0
press $(spot 95 95);      shows 86 89 stop_down;    xdotool mouseup 1;       waits "" ' Stopped '
shows 49 27 background;   shows 35 75 track
press $(spot 115 95);     shows 109 89 next_down;   xdotool mouseup 1;       waits song '^song 3 '
press $(spot 20 95);      shows 17 89 previous_down; xdotool mouseup 1;      waits song '^song 2 '
press $(spot 180 95);     shows 165 90 shuffle_down; xdotool mouseup 1;      waits "" ' shuffle'
shows 165 90 shuffle_lit
press $(spot 180 95);     shows 165 90 shuffle_lit_down; xdotool mouseup 1
press $(spot 220 95);     shows 212 90 repeat_down; xdotool mouseup 1;       waits "" ' repeat$'
shows 212 90 repeat_lit;  click $(spot 220 95);     waits "" ' of 60$'
# Pressed, and then left without letting go.
for one in "10 7 menu" "248 7 minimize" "268 7 close"; do
  read -r x y name <<< "$one"
  press $(spot $x $y);    shows $((x - 2)) $((y - 2)) ${name}_down
  xdotool mousemove --window "$window" $(spot 100 250) mouseup 1; shows $((x - 2)) $((y - 2)) $name
done
# The small signs under the list do the same.
click $(spot 163 337);                         waits "" ' Stopped '
click $(spot 143 337);                         waits "" ' Playing '
click $(spot 153 337);                         waits "" ' Paused '
click $(spot 173 337);                         waits song '^song 3 '
click $(spot 133 337);                         waits song '^song 2 '

# The sliders. The knob's middle goes where the mouse is.
click $(spot 114 62);                          waits "" ' at volume 0 '
shows 150 58 volume_0;    shows 110 62 volume_knob
click $(spot 140 62);                          waits "" ' at volume 51 '
shows 108 58 volume_14;   shows 135 62 volume_knob
press $(spot 165 62);     shows 160 60 volume_knob_down; xdotool mouseup 1;  waits "" ' at volume 100 '
# A slider that is held when the size changes is let go.
press $(spot 114 62);                          waits "" ' at volume 0 '
key ctrl+d;                                    waits look ' at 1100x1392$'
xdotool mousemove --window "$window" $(spot 200 90); sleep 0.3; waits "" ' at volume 0 '
xdotool mouseup 1
key ctrl+d; key ctrl+d;                        waits look ' at 825x1044$'
click $(spot 165 62);                          waits "" ' at volume 100 '
click $(spot 45 95); waits "" ' Playing '; key c; waits "" ' Paused '
click $(spot 143 76);                          waits "" '^31.[0-9] Paused'
shows 139 76 knob
# The small clock: a space for the minus, 0 0, 3 1.
shows 193 334 letter_0_30; shows 202 334 letter_1_0; shows 204 334 letter_1_0; shows 212 334 letter_1_3
press $(spot 143 76);     shows 139 76 knob_down;   xdotool mouseup 1;       shows 139 76 knob
# Each time that it is paused, the clock shows for a second first.
for _ in 1 2 3; do
  key c; waits "" ' Playing '; sleep 0.4; key c; waits "" ' Paused '; sleep 0.1
  [ "$(color $(spot 49 27))" = "$(of digit_0)" ] || fail "the clock was gone at once when paused"
done
# Time left has a minus. This kind of skin has none in the size of the digits.
click $(spot 60 32);                           waits "" ' left$'
shows 79 27 digit_2;      shows 40 32 digit_2
# The scroll bar, the wheel, and a click on a row.
click $(spot 263 305);                         waits list '\|29 Song 29 .*\|40 Song 40 '
shows 261 300 list_knob
press $(spot 263 305);    shows 261 300 list_knob_down; xdotool mouseup 1
xdotool mousemove --window "$window" $(spot 100 200) click 4; waits list '^list [^|]*\|26 Song 26 '
twice $(spot 100 145);                         waits song '^song 26 '

# The search has a window of its own, in our own look. The folders use the list.
key j; finder
xdotool type --delay 0 "song 3";               waits finder '^finder \(13 of 40\) \|Find song 3\|3 .*\|13 .*\|38 '
finds 698 600;                                 waits finder '\|39 '
key Escape
click $(spot 25 325); click $(spot 25 325);      waits list 'Add the 40 songs here'
press $(spot 145 95);     shows 137 90 eject_down;  xdotool mouseup 1;       waits list 'Play the 40 songs here'
click $(spot 145 95);                          waits list '^list \(40 songs'

# The D and Ctrl+D change the size.
click $(spot 13 50);                           waits look ' at 1100x1392$'
scale=4; shows 1 1 title_bar; shows 274 347 list_bottom_right; shows 109 89 next
key ctrl+d;                                    waits look ' at 550x696$'
scale=2; shows 1 1 title_bar; shows 274 347 list_bottom_right; shows 109 89 next
key ctrl+d;                                    waits look ' at 825x1044$'
scale=3

# Choosing a skin: from the menu key or with K. The look changes with each step.
click $(spot 10 7);                            waits list '^list \(Skins\) \| Rattleamp.s own look \| Plain \| bad huge \| bad text \| flat \| more digits \| no balance \| no knobs \| only main \| other sizes \| zipped $'
shows 14 197 "the skin that is on" "7 8 200"
key Down;                                      waits look '^look more digits at'
shows 40 27 minus
key Down;                                      waits look '^look no balance at'
shows 178 58 volume_0
key Down;                                      waits look '^look no knobs at'
shows 195 60 "a balance picture without a knob" "3 200 5"
key c;                                         waits "" ' Paused '
click $(spot 143 76);                          waits "" '^31.[0-9] Paused'
shows 139 76 "a seek picture without a knob" "1 2 200"
key c;                                         waits "" ' Playing '
key Down;                                      waits look '^look only main at'
shows 5 60 background
[ "$(color $(spot 20 92))" != "$(of previous)" ] || fail "a picture stayed from the skin before"
key Down;                                      waits look '^look other sizes at'
shows 108 58 "a volume picture of one color" "9 99 199"
shows 160 60 "a volume picture without a knob" "9 99 199"
key Down;                                      waits look '^look zipped at'
key Down;                                      sleep 0.3; waits look '^look zipped at'
click $(spot 60 184);                          waits look '^look bad text: This is not a skin'
waits list 'bad text Can.t be used'
shows 1 1 title_bar
click $(spot 60 171);                          waits look '^look bad huge: This is not a skin'
key Up;                                        waits look '^look Plain at'
shows 5 60 "the plain skin" "198 182 147"
key Up;                                        waits look '^look Rattleamp.s own look at 724x718$'
key Return;                                    waits list '^list \(40 songs'
key k Down Escape;                             waits look '^look Plain at'; waits list '^list \(40 songs'
# In our own look there is no size to change, and nothing moves.
key k Up Escape;                               waits look '^look Rattleamp.s own look at'
xdotool mousemove --window "$window" 300 500 click 4 click 4 click 4; sleep 0.3
before=$(last list)
key ctrl+d; sleep 0.3
[ "$(last list)" = "$before" ] || fail "the size key moved the list: $(last list)"
waits look ' at 724x718$'
key k Down Escape;                             waits look '^look Plain at 825x1044$'
key k k;                                       sleep 0.2; waits list '^list \(40 songs'
# Going through them as fast as possible ends at the right one.
key k Down Down Down;                          waits look '^look flat at'
waits "" ' Playing '
last "" | grep -q Playing || fail "changing skins stopped the music"

# A long title moves, and the clock has room for 99 minutes.
mkdir -p build/tests/classic-long
ln -f "build/tests/long/10 hours.mp3" "build/tests/classic-long/A name that has more letters than there is room for.mp3"
with flat build/tests/classic-long
waits list ' 10:00:17$'
letters=$(for _ in $(seq 20); do color $(spot 112 28); sleep 0.1; done | sort -u | wc -l)
[ $letters -ge 4 ] || fail "a long title does not move on: $letters different letters came first"
key x; waits "" ' Playing .* of 3601[78]$'; key c; waits "" ' Paused '
click $(spot 56 76);                           waits "" '^4[0-9]{3}.[0-9] Paused'
shows 49 27 digit_7;      shows 61 27 digit_2

# A total that is too long loses its words first.
mkdir -p build/tests/classic-many
for n in $(seq 1000); do ln -f build/tests/long/minute.mp3 build/tests/classic-many/$n.mp3; done
with flat build/tests/classic-many
waits list '1000 songs, 16:40:'
shows 153 321 letter_1_27; shows 168 321 letter_1_6; shows 188 321 letter_1_12

# A title that the skin has no letters for is written in the color of the letters that it has.
mkdir -p build/tests/classic-far
ln -f build/tests/good/stereo.mp3 build/tests/classic-far/名前.mp3
with Plain build/tests/classic-far
sleep 0.3; [ -z "${PICTURE:-}" ] || import -silent -window "$window" "$PICTURE"
found=$(import -silent -window "$window" -crop 200x30+333+74 -depth 8 rgb:- 2> /dev/null | od -An -v -tu1 -w3 | grep -c '51 *41 *29')
[ $found -gt 0 ] || fail "the title is not in the color of the letters"

# A name that isn't in the list is an error, and is never used as a place.
for name in nothing ../skins/flat "$HOME/skins/flat.wsz" ""; do
  timeout 5 build/rattleamp --skin "$name" $music > $said 2>&1
  [ $? = 1 ] && grep -q '^There is no skin called' $said || fail "--skin \"$name\": $(cat $said)"
done

# A helper that has been taken over can send anything.
fake=$(mktemp -d)
trap 'kill $player $screen 2> /dev/null; rm -rf "$fake"' EXIT
cp build/*.ttf build/plain.wsz build/rattleamp "$fake/"
real=$PWD/build/rattleamp-decoder
"$real" skin < "$HOME/skins/flat.wsz" > "$fake/good"
# sends WHAT COMMAND: the second time that a skin is wanted, which is after the plain one.
sends() {
  rm -f "$fake/plain done"
  printf '#!/bin/bash\n[ $1 = skin ] || exec "%s" $1\n[ -e "%s" ] || { : > "%s"; exec "%s" skin; }\ncd "%s"\n%s\n' \
    "$real" "$fake/plain done" "$fake/plain done" "$real" "$fake" "$2" > "$fake/new"
  chmod +x "$fake/new"
  # A new file, as the one before may still be running.
  mv "$fake/new" "$fake/rattleamp-decoder"
  program="$fake/rattleamp" with flat
  last look | grep -q "^look flat$3" || fail "$1: $(last look)"
  kill -0 $player || fail "$1: the player ended"
}
# A skin that takes a while. Choosing another look meanwhile is final, and a search stays open.
printf '#!/bin/bash\n[ $1 != skin ] || sleep 1\nexec "%s" $1\n' "$real" > "$fake/rattleamp-decoder"
chmod +x "$fake/rattleamp-decoder"
kill $player; wait $player 2> /dev/null
"$fake/rattleamp" --skin flat $music > $said 2>&1 &
player=$!
find_window
key j; finder
waits look '^look flat at 825x1044$';          waits finder 'Find '
key Escape k; key Up Up Up Up Up;                             waits look '^look Rattleamp.s own look at'
sleep 2;                                       waits look '^look Rattleamp.s own look at'
refused=": This is not a skin"
sends "a proper skin" "exec cat good" " at 825"
sends "one byte less" "exec head -c 983207 good" "$refused"
sends "one byte more" "cat good; printf x" "$refused"
sends "endless bytes" "exec cat /dev/urandom" "$refused"
sends "another mark" "printf X; tail -c +2 good" "$refused"
sends "a picture that is too wide" "head -c 4 good; printf '\\x59\\x01'; tail -c +7 good" "$refused"
sends "the largest sizes" "head -c 4 good; head -c 48 /dev/zero | tr '\\0' '\\377'; tail -c +53 good" "$refused"
sends "any colors at all" "head -c 56 good; head -c 983152 /dev/urandom" " at 825"
sends "a failure at the end" "cat good; exit 1" "$refused"
sends "nothing for a long time" "exec sleep 60" "$refused"

[ $failed = 0 ] && echo "Classic: all tests passed."
exit $failed
