#!/bin/bash
# Changing the list: selecting, removing, moving, sorting and adding, the menu, stopping after a song,
# and jumping to a time.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh

good=build/tests/good/stereo.mp3
minute=build/tests/long/minute.mp3
music=build/tests/edit
export HOME=$PWD/$music/home
rm -rf $music
mkdir -p $music/{seven,many,far/inner,home/skins}
# Without a pause, the same key twice counts as holding it down.
key() { xdotool key --delay 40 "$@"; }
open() { start "$1"; xdotool windowfocus --sync "$window"; }
# with MODIFIER ROW: a click with a key held down.
with() { xdotool keydown $1; click $(row $2); xdotool keyup $1; }
# order LETTERS: until the list has the songs named so, in this order. A * is before a selected one.
order() {
  local want=""
  for one in "$@"; do want+="\\|${one//\*/\\*} [^|]*"; done
  waits list "^list [^|]*$want\$"
}

for n in a b c d e f g; do ln $minute $music/seven/$n.mp3; done
for n in 1 2 3; do ln $good $music/far/x$n.mp3; done
ln $good $music/far/inner/y.mp3
files=$(find $music/seven -type f | sort | xargs md5sum | md5sum)

# Selecting: with Ctrl one at a time, with Shift all in between, and a plain click plays and selects none.
open $music/seven
waits list '7 songs, 7:00'
with ctrl 2;                    order "1 a" "*2 b" "3 c" "4 d" "5 e" "6 f" "7 g"
with ctrl 4;                    order "1 a" "*2 b" "3 c" "*4 d" "5 e" "6 f" "7 g"
with ctrl 2;                    order "1 a" "2 b" "3 c" "*4 d" "5 e" "6 f" "7 g"
with ctrl 5
with shift 7;                   order "1 a" "2 b" "3 c" "4 d" "*5 e" "*6 f" "*7 g"
with shift 3;                   order "1 a" "2 b" "*3 c" "*4 d" "*5 e" "6 f" "7 g"
key ctrl+a;                     order "*1 a" "*2 b" "*3 c" "*4 d" "*5 e" "*6 f" "*7 g"
key ctrl+a;                     order "*1 a" "*2 b" "*3 c" "*4 d" "*5 e" "*6 f" "*7 g"
with ctrl 1; key Escape;        order "1 a" "2 b" "3 c" "4 d" "5 e" "6 f" "7 g"
with ctrl 1; waits "" ' Stopped '
twice $(row 3);                 order "1 a" "2 b" "*3 c" "4 d" "5 e" "6 f" "7 g"; waits song '^song 3 of 7: c$'; waits "" ' Playing '
key Escape Delete;              waits list '^list \(Click a song to select it\)'; key c; waits "" ' Paused '

# One click is enough to take a song out. Turning the selection around counts the song that is on too.
open $music/seven; waits list '7 songs, 7:00'
click $(row 4); key Delete;     order "1 a" "2 b" "3 c" "4 e" "5 f" "6 g"; [ -f $music/seven/d.mp3 ] || fail "the file of a removed song is gone"
key x; waits "" ' Playing '; key ctrl+i; order "*1 a" "*2 b" "*3 c" "*4 e" "*5 f" "*6 g"
click $(row 1); key ctrl+i;     order "1 a" "*2 b" "*3 c" "*4 e" "*5 f" "*6 g"; key ctrl+i; order "*1 a" "2 b" "3 c" "4 e" "5 f" "6 g"
open $music/seven; waits list '7 songs, 7:00'; twice $(row 3); waits song '^song 3 of 7: c$'; waits "" ' Playing '; key Escape c; waits "" ' Paused '

# Moving, one place for each press, up to the ends. The song that is on stays on.
with ctrl 2; with ctrl 3
key alt+Up;                     order "*1 b" "*2 c" "3 a" "4 d" "5 e" "6 f" "7 g"; waits song '^song 2 of 7: c$'
key alt+Up;                     order "*1 b" "*2 c" "3 a" "4 d" "5 e" "6 f" "7 g"
with ctrl 5
key alt+Up;                     order "*1 b" "*2 c" "3 a" "*4 e" "5 d" "6 f" "7 g"
key alt+Down alt+Down;          order "1 a" "2 d" "*3 b" "*4 c" "5 f" "*6 e" "7 g"
key alt+Down alt+Down alt+Down alt+Down
order "1 a" "2 d" "3 f" "4 g" "*5 b" "*6 c" "*7 e"
waits song '^song 6 of 7: c$'; waits "" ' Paused '

# Removing never touches the sound. A paused song that is removed stays paused, and goes on. tests/taken\ out.sh has more.
key Delete;                     order "1 a" "2 d" "3 f" "4 g"
waits song '^song - of 4: c$';  waits "" ' Paused '
twice $(row 2);                 waits "" ' Playing '
key Delete;                     order "1 a" "2 f" "3 g"; waits song '^song - of 3: d$'; waits "" ' Playing '
key ctrl+n;                     waits list '^list \(0 songs\) Open a folder'; sleep 0.3; waits "" ' Playing '; key v; waits "" ' Stopped '; waits song '^song : Nothing loaded'
key x Delete ctrl+n b z s s ctrl+v ctrl+j alt+Up ctrl+r; sleep 0.3; kill -0 $player || fail "it ended with an empty list"
[ "$(find $music/seven -type f | sort | xargs md5sum | md5sum)" = "$files" ] || fail "a file was changed or removed"

# Sorting.
open $music/seven
waits list '7 songs, 7:00'; twice $(row 2); waits "" ' Playing '; key Escape c; waits "" ' Paused '
key ctrl+r;                     order "1 g" "2 f" "3 e" "4 d" "5 c" "6 b" "7 a"; waits song '^song 6 of 7: b$'
key ctrl+shift+2;               order "1 a" "2 b" "3 c" "4 d" "5 e" "6 f" "7 g"
for _ in 1 2 3 4 5; do
  key ctrl+shift+r; sleep 0.2
  last list | grep -q '|1 a .*|2 b .*|3 c .*|4 d ' || break
done
last list | grep -q '|1 a .*|2 b .*|3 c .*|4 d ' && fail "mixing did not change the order"
[ "$(last list | grep -oE '[a-g] 1:00' | sort | xargs)" = "a 1:00 b 1:00 c 1:00 d 1:00 e 1:00 f 1:00 g 1:00" ] || fail "mixing lost a song: $(last list)"
waits song ': b$'; waits "" ' Paused '
key ctrl+shift+1;               order "1 a" "2 b" "3 c" "4 d" "5 e" "6 f" "7 g"

# The queue and shuffle stay with their songs. When shuffling, each that is left plays once.
xdotool mousemove --window "$window" $(row 7) click 3; waits list '\|7 g \[1\]'
key ctrl+r;                     waits list '\|1 g \[1\]'
key ctrl+n
open $music/seven
waits list '7 songs, 7:00'; key s; waits "" ' shuffle'; key x; waits "" ' Playing '
with ctrl 3; with ctrl 6; key Delete; waits list '^list \(Removed 2 songs\)'
for _ in $(seq 8); do key b; sleep 0.1; done
heard=$(grep -a '^song .* of 5:' $said | awk '{ print $NF }' | sort | uniq -d | xargs)
[ -z "$heard" ] || fail "these played twice when shuffled: $heard"
[ "$(grep -a '^song .* of 5:' $said | awk '{ print $NF }' | sort -u | xargs)" = "a b d e g" ] || fail "not all that were left played: $(grep -a '^song' $said)"

# Removing the last one in the shuffled order never brings back songs that were heard.
open $music/seven
waits list '7 songs, 7:00'; key s x; waits "" ' Playing .* shuffle'
for _ in 1 2 3 4 5 6; do key b; sleep 0.1; done
last=$(last song); before=$(grep -ac '^song' $said)
place=$(echo "$last" | cut -d ' ' -f 2)
with ctrl $place; key Delete;   waits list '^list \(Removed 1 song\)'
key b b; sleep 0.3
[ $(($(grep -ac '^song' $said) - before)) -le 1 ] || fail "songs came again after removing the last: $(grep -a '^song' $said | tail -n 3)"
# Songs that are added while shuffling get their turn. Removed ones leave the queue.
open $music/far
waits list '3 songs, 0:0'; key s
click $folder;                  waits list 'Add'
click $(plus 2);                waits list '^list \(Added 4 songs\)'
click $folder;                  waits list '\|7 y '
for n in 1 2 3; do xdotool mousemove --window "$window" $(row $n) click 3; done
waits list '\|3 [^|]*\[3\]'
with ctrl 1; key Delete;        waits list '\|1 [^|]* \[1\] [^|]*\|2 [^|]* \[2\] '
key x
for _ in $(seq 8); do key b; sleep 0.1; done
[ "$(grep -a '^song .* of 6:' $said | cut -d ' ' -f 2 | sort -u | xargs)" = "1 2 3 4 5 6" ] || fail "not all played after adding: $(grep -a '^song' $said)"

# Adding: a click on the right end of the row. The rest goes on.
open $music/far
waits list '3 songs, 0:0'
click $folder;                  waits list '\|> Play the 3 songs here \+ Add\|> Play everything, with the folders inside \+ Add'
click $(plus 1);                waits list '^list \(Added 3 songs\) \|> Play'
click $(plus 2);                waits list '^list \(Added 4 songs\) \|> Play'
click $folder;                  waits list '^list \(10 songs, .*\|4 x1 .*\|7 x1 '
waits "" ' Stopped '
key ctrl+n
click $folder;                  waits list '\|> Play the 3 songs here \|'
click $(plus 1);                waits "" ' Playing '; waits list '^list \(3 songs'

# The menu does the same, with the mouse or the keys.
click $menu;                    waits list '^list \(What to do\) \| Remove the selected songs Delete\| Remove all'
xdotool click 5 click 5; waits list '\|[^|]*Sort by title[^|]*\|[^|]*Sort by file'
click $(row 5);                 waits list '^list \(3 songs.*\|1 x3 .*\|2 x2 .*\|3 x1 '
key m Down Down Down Down Down;  sleep 0.2; key Return; waits list '\|\*1 x3 .*\|\*2 x2 .*\|\*3 x1 '
key m;                          waits list 'What to do'; key Escape; waits list '^list \(3 songs'
key m; for _ in $(seq 15); do key Down; done; waits list '\| Open a playlist Ctrl.O$'
key m;                          waits list '^list \(3 songs'
key m Up Return;                waits list '^list \(Removed 3 songs\)'

# The keys for the selection, and for what stays.
open $music/seven; waits list '7 songs, 7:00'
with ctrl 2; with ctrl 5; key ctrl+i; order "*1 a" "2 b" "*3 c" "*4 d" "5 e" "*6 f" "*7 g"
key Escape ctrl+Delete;         waits list '^list \(Click a song to select it\) \|1 a .*\|7 g '
with ctrl 3; key x;             waits "" ' Playing '; with ctrl 1; with ctrl 6; key ctrl+Delete
waits list '^list \(Removed 4 songs\)'; order "*1 a" "*2 c" "*3 f"; waits song '^song 1 of 3'; waits "" ' Playing '
# Also if the song that is on goes: it plays on.
key Escape; with ctrl 3; key ctrl+Delete; order "*1 f"; waits song '^song - of 1: a'; waits "" ' Playing '
# Of songs that are there twice one stays: the one that is on, so that it goes on, or else the first.
open $music/seven; waits list '7 songs, 7:00'
key shift+Delete;               waits list '^list \(No song is there twice\)'
click $folder; click $(plus 1); click $folder; waits list '14 songs'
key End; waits list '\|8 a .*\|14 g '
twice $(row 3);                 waits song '^song 10 of 14: c'; waits "" ' Playing .* of 60$'; songs=$(grep -ac Playing $said)
key shift+Delete;               waits list '^list \(Removed 7 songs\)'; waits song '^song 9 of 7|^song [0-9] of 7: c'
order "1 a" "2 b" "3 d" "4 e" "5 f" "6 g" "*7 c"
sleep 0.5; [ "$(grep -ac Playing $said)" = "$songs" ] || fail "taking out doubles disturbed the song"
# Songs whose files are gone.
mkdir -p $music/gone; for n in $(seq 1000 3999); do ln $minute $music/gone/$n.mp3; done
open $music/gone; key x;        waits "" ' Playing '
key alt+Delete;                 waits list '^list \(No files are missing\)'
rm $music/gone/1000.mp3 $music/gone/1002.mp3 $music/gone/[23]*.mp3
key alt+Delete;                 waits list '^list \(Removed 2002 songs\) \|1 1001 .*\|2 1003 '; waits song '^song - of 998: 1000'; waits "" ' Playing '

# The keys under the list. One can click twice, or press, go to an item, and let go there.
open $music/seven; waits list '7 songs, 7:00'
bottom=684
move() { xdotool mousemove --window "$window" "$1" "$2"; }
click 51 $bottom;               waits popup '^popup Folder File$'
click 136 $bottom;              waits popup '^popup Misc... All Crop Selected$'
click 136 $bottom;              waits popup '^popup$'
# A click elsewhere only closes it.
click 227 $bottom;              waits popup '^popup Invert None All$'
click $(row 5);                 waits popup '^popup$'; sleep 0.2; waits "" ' Stopped '; waits song '^song 1 '
key x; click 227 $bottom; key c; waits popup '^popup$'; waits "" ' Paused '
click 227 $bottom; key Escape;  waits popup '^popup$'
click 227 $bottom; move 300 500; xdotool click 5; waits popup '^popup$'; waits list '\|1 a '
# All, None and Invert.
click 227 $bottom; click 227 639; order "*1 a" "*2 b" "*3 c" "*4 d" "*5 e" "*6 f" "*7 g"
click 227 $bottom; click 227 596; order "1 a" "2 b" "3 c" "4 d" "5 e" "6 f" "7 g"
with ctrl 2; press 227 $bottom; move 227 640; move 227 553; xdotool mouseup 1; order "*1 a" "2 b" "*3 c" "*4 d" "*5 e" "*6 f" "*7 g"
# Letting go beside everything does nothing.
press 227 $bottom; move 227 600; move 500 400; xdotool mouseup 1; waits popup '^popup$'; order "*1 a" "2 b" "*3 c" "*4 d" "*5 e" "*6 f" "*7 g"
# Selected, and Crop.
click 136 $bottom; click 136 639; waits list '^list \(Removed 6 songs\) \|1 b '
click $folder; click $(plus 1); click $folder; waits list '\|8 g|\|7 f '; with ctrl 4
click 136 $bottom; click 136 596; waits list '^list \(Removed 7 songs\) \|\*1 c '
# The list beside Misc and Sort.
click $folder; click $(plus 1); click $folder; waits list '\|2 a '
click 136 $bottom; move 136 510; waits popup 'Selected\|Remove missing files Alt\+Delete\|Remove duplicate entries Shift\+Delete$'
click 136 510;                  waits popup 'Remove missing'
click 300 510;                  waits list '^list \(Removed 1 song\)'; order "*1 c" "2 a" "3 b" "4 d" "5 e" "6 f" "7 g"
press 307 $bottom; move 307 640; move 307 553; move 500 470; xdotool mouseup 1; order "1 a" "2 b" "*3 c" "4 d" "5 e" "6 f" "7 g"
click 307 $bottom; click 307 596; waits list 'About this song'
click 307 $bottom; waits list '\|1 a '; click 307 639; waits list 'What to do'
# New, save and load.
click 651 $bottom; click 651 596; waits list '\|Find '; xdotool type --delay 40 mine; key Return; waits list '^list \(Saved'
click 651 $bottom; click 651 553; waits list '^list \(0 songs'
click 651 $bottom; click 651 639; waits list 'Playlists.*mine'; click $(row 1); waits list '\|7 g '
# Adding never costs the list, wherever the click is.
click 51 $bottom; click 51 639; waits list 'Add the 7 songs here \+ Add\| a \+ Add\| b \+ Add'
click $(row 3);                 waits list '^list \(Added 1 song\)'; click $(row 1); waits list '^list \(Added 7 songs\)'
key Escape;                     waits list '^list \(15 songs'
click 51 $bottom; click 51 596; waits list 'Add the 7 songs here \+ Add$'; key Escape
click $folder;                  waits list 'Play the 7 songs here \+ Add$'; key Escape
# In the smallest list everything can still be reached.
waits look ' at 724x718$'
press 712 706; for y in 680 640 600 560 500 450 300; do move 712 $y; sleep 0.05; done; sleep 0.2; xdotool mouseup 1; waits look ' at 724x566$'
click 136 532; move 136 358;    waits popup 'Remove missing'; click 136 532
click 307 532; move 307 401;    waits popup 'Sort by title'; click 500 340; waits popup '^popup$'

# Stop after this song. The next one is ready, and only this once.
open $music/far
key ctrl+v;                     waits list '\|1 x1 \[stop\]'
key ctrl+v;                     waits list '\|1 x1 0:03'
key ctrl+v x;                   waits "" ' Playing '
waits song '^song 2 of 3';      waits "" '^0.0 Stopped '; waits list '\|1 x1 0:03\|2 x2 0:03'
key x;                          waits song '^song 3 of 3'
# It is about the song that is on, and not about any row.
key ctrl+v;                     waits list '\[stop\]'
with ctrl 3; key Delete;        waits list '^list \(Removed 1 song\) \|1 x1 0:03\|2 x2 0:03'
key ctrl+v ctrl+n;              waits list '^list \(0 songs'
click $folder; click $(row 1);  waits list '\|1 x1 0:03'
open $music/seven

# Jumping to a time.
waits list '7 songs, 7:00'
key ctrl+j;                     waits list '^list \(Play a song first\)'
key x;                          waits "" ' of 60$'; key c; waits "" ' Paused '
jump() { key ctrl+j; waits list '\|Find '; xdotool type --delay 0 "$1"; key Return; }
jump 30;                        waits "" '^30.0 Paused'; waits list '^list \(7 songs'
jump 0:45;                      waits "" '^45.0 Paused'
jump 0:0:5;                     waits "" '^5.0 Paused'
jump "a1b0x";                   waits "" '^10.0 Paused'
jump 99:59:59;                  waits "" '^60.0 Paused'
# What isn't a time does nothing, and can be corrected.
for wrong in ":" "1:" ":1" "1::2" "1:2:3:4" "99999999"; do
  key ctrl+j; xdotool type --delay 0 "$wrong"; key Return; sleep 0.1
  kill -0 $player 2> /dev/null || fail "the player ended after \"$wrong\""
  key Escape
done
key ctrl+j; waits list '\|Find '; key Return; waits list '\|Find '
xdotool type --delay 0 "2x5"; key BackSpace Return; waits "" '^2.0 Paused'
key ctrl+j;                     waits list '\|Find '; key Escape; waits list '^list \(7 songs'
# A time is for the song that was on when it was asked for.
key x; waits "" ' Playing '
key ctrl+j; xdotool type --delay 0 "40"; waits list '\|Find 40'
key Escape; key ctrl+j; xdotool type --delay 0 "59"; key Return
key ctrl+j; xdotool type --delay 0 "40"
waits song '^song 2 of 7';      waits list '^list \(7 songs'
key Return; sleep 0.2;          waits "" '^[0-3].[0-9] '
key z;                          waits "" ' of 60$'; key c; waits "" ' Paused '
# The rows are one lower while something is typed, and the last one can be reached.
key ctrl+j;                     waits list '\|6 f [^|]*$'
xdotool mousemove --window "$window" 300 500 click 5; waits list '\|Find \|2 b .*\|7 g '
twice $(row 2);                 waits song '^song 2 of 7'
key Escape;                     waits list '\|1 a .*\|7 g '
# Only what can be seen is changed: not while the folders show. Holding a key counts once.
key ctrl+a; click $folder;      waits list 'Play the 7 songs'
key Delete ctrl+n ctrl+r alt+Down; key Escape; waits list '\|\*1 a .*\|\*7 g '
xdotool keydown Escape; sleep 1; xdotool keyup Escape
key ctrl+a m; xdotool keydown Escape; sleep 1; xdotool keyup Escape; waits list '\|\*1 a '
xdotool keydown ctrl keydown r; sleep 1.5; xdotool keyup r keyup ctrl; waits list '\|\*1 g '

# Songs that go while their titles are still being found never give theirs to another.
for n in $(seq 100 399); do
  printf 'ID3\x03\0\0\0\0\0\x1eTIT2\0\0\0\x05\0\0\0T%sTPE1\0\0\0\x01\0\0\0\0\0\0' $n | cat - $good > $music/many/$n.mp3
done
open $music/many
for _ in 1 2 3 4; do with ctrl 1; with shift 3; key Delete; key ctrl+r; done
waits list '^list \(288 songs, '
key ctrl+shift+2
key Escape; waits list '^list \(288 songs, '
wrong=
for _ in $(seq 42); do
  for one in $(last list | grep -aoE '[0-9]+ T?[0-9]{3} 0:03' | tr ' ' /); do
    [[ $one == */T* ]] || wrong+=" $one"
  done
  xdotool mousemove --window "$window" 300 500 click 5 click 5; sleep 0.05
done
[ -z "$wrong" ] || fail "songs without their title:$wrong"
[ $(last list | grep -aoE 'T[0-9]{3}' | sort -u | wc -l) = 7 ] || fail "the same title twice: $(last list)"

# No more than 20000 songs.
mkdir -p $music/top
for n in $(seq 5100); do ln $good $music/top/$n.mp3; done
open $music/top
waits list '^list \(First 5000 songs'
click $folder
for total in 10000 15000 20000 20000; do click $(plus 1); sleep 0.5; done
waits list '^list \(Added 0 songs\)'
click $folder;                  waits list '^list \(First 20000 songs'

# With a skin, its own keys do it: Sel, Rem, Misc and List.
cp build/tests/skins/flat.wsz "$HOME/skins/"
[ -z "$player" ] || { kill $player; wait $player; } 2> /dev/null
build/rattleamp --skin flat $music/seven > $said 2>&1 &
player=$!
waits look 'at 825x1044'
window=$(xdotool search --onlyvisible --name '^Rattleamp$' | head -n 1); xdotool windowfocus --sync "$window"
spot() { echo $(($1 * 3 + 1)) $(($2 * 3 + 1)); }
waits list '7 songs, 7:00'
xdotool keydown ctrl; click $(spot 100 160); xdotool keyup ctrl; order "1 a" "*2 b" "3 c" "4 d" "5 e" "6 f" "7 g"
click $(spot 53 325);           waits popup '^popup Misc... All Crop Selected$'
click $(spot 53 325);           waits list '^list \(Removed 1 song\) \|1 a .*\|2 c '; waits popup '^popup$'
click $(spot 82 325) ; click $(spot 82 325); order "*1 a" "*2 c" "*3 d" "*4 e" "*5 f" "*6 g"
click $(spot 82 325) ; click $(spot 82 307); order "1 a" "2 c" "3 d" "4 e" "5 f" "6 g"
click $(spot 111 325); click $(spot 111 325); waits list 'What to do'
click $(spot 111 325);          waits list '^list \(6 songs'; waits popup '^popup Sort... Info More$'
xdotool mousemove --window "$window" $(spot 111 288); waits popup 'More\|Sort by title .*\|Turn the order around Ctrl\+R\|'
click $(spot 200 281);          waits list '\|1 g .*\|6 a '
click $(spot 25 325); click $(spot 25 325); waits list 'Add the 7 songs here \+ Add'
click $(spot 100 145);          waits list 'Added 7 songs'

[ $failed = 0 ] && echo "Edit: all tests passed."
exit $failed
