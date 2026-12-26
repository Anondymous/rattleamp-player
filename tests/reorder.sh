#!/bin/bash
# Playing the selected song with Enter, dragging songs up and down, and the keys in the list of folders.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh

minute=build/tests/long/minute.mp3
music=build/tests/reorder
rm -rf $music
mkdir -p $music/{seven,many,top/{A/inner,B,C}}
for n in a b c d e f g; do ln $minute $music/seven/$n.mp3; done
for n in $(seq 100 199); do ln $minute $music/many/$n.mp3; done
for n in 1 2; do ln $minute $music/top/A/a$n.mp3; done
ln $minute $music/top/A/inner/i.mp3; ln $minute $music/top/C/c.mp3; ln $minute $music/top/B/b.mp3
key() { xdotool key --delay 40 "$@"; }
open() { start "$1"; xdotool windowfocus --sync "$window"; }
with() { xdotool keydown $1; click $(row $2); xdotool keyup $1; }
# order LETTERS: until the list has the songs named so, in this order. A * is before a selected one.
order() {
  local want=""
  for one in "$@"; do want+="\\|${one//\*/\\*} [^|]*"; done
  waits list "^list [^|]*$want\$"
}
# hold ROW: presses the button there. over ROW: moves there, and past the last row if there are fewer.
hold() { press $(row $1); sleep 0.05; }
over() { xdotool mousemove --window "$window" $(row $1); sleep 0.08; }
drop() { xdotool mouseup 1; sleep 0.05; }

# Enter plays the selected song. Of several, the one that was clicked last.
open $music/seven; waits list '7 songs, 7:00'
key Return;                     waits list '^list \(Click a song to select it\)'; waits "" ' Stopped '
click $(row 4); key Return;     waits song '^song 4 of 7: d$'; waits "" ' Playing '
with ctrl 6; key Return;        waits song '^song 6 of 7: f$'
with ctrl 6; key KP_Enter;      waits song '^song 4 of 7: d$'
key c; waits "" ' Paused '; key Return; waits "" ' Playing '
# In the window for finding a song it is for that, also if it is held down.
click $(row 2); key j; finder; key g; waits finder 'Find g'
xdotool keydown Return; sleep 1.5; xdotool keyup Return
waits song '^song 7 of 7: g$'; waits finder '^finder$'; sleep 0.3; waits song '^song 7 of 7: g$'
order "1 a" "2 b" "3 c" "4 d" "5 e" "6 f" "*7 g"; click $(row 2); key Return; waits song '^song 2 of 7: b$'; key c; waits "" ' Paused '

# Up and Down are for the volume at first and after a click on the player. After a click in the list they select, up to the
# ends, and the list scrolls along.
open $music/seven; waits list '7 songs, 7:00'
key Down;                       waits "" ' at volume 90 '; order "1 a" "2 b" "3 c" "4 d" "5 e" "6 f" "7 g"
click $(row 3); key Down Down;  order "1 a" "2 b" "3 c" "4 d" "*5 e" "6 f" "7 g"; key Up; order "1 a" "2 b" "3 c" "*4 d" "5 e" "6 f" "7 g"
key Return;                     waits song '^song 4 of 7: d$'; waits "" ' Playing at volume 90 '; key c; waits "" ' Paused '
with ctrl 6; key Up;            order "1 a" "2 b" "3 c" "4 d" "*5 e" "6 f" "7 g"
key Escape Up;                  order "1 a" "2 b" "3 c" "*4 d" "5 e" "6 f" "7 g"
key Up Up Up Up Up;             order "*1 a" "2 b" "3 c" "4 d" "5 e" "6 f" "7 g"; key Down Down Down Down Down Down Down Down; order "1 a" "2 b" "3 c" "4 d" "5 e" "6 f" "*7 g"
click 300 25; key Up;           waits "" ' at volume 100 '; order "1 a" "2 b" "3 c" "4 d" "5 e" "6 f" "*7 g"
click $(row 1); key alt+e; waits dock ' closed$'; key Down; waits "" ' at volume 90 '; key alt+e; waits dock ' open$'; key Down; order "1 a" "*2 b" "3 c" "4 d" "5 e" "6 f" "7 g"
# After songs were taken out they go on from there, and not from the song that is on.
click $(row 5); key Delete Down; order "1 a" "2 b" "3 c" "4 d" "*5 f" "6 g"; key Delete Up; order "1 a" "2 b" "3 c" "*4 d" "5 g"; key Down Delete Down; order "1 a" "2 b" "3 c" "*4 d"
key ctrl+n Down Up Return;      waits list '^list \([^)]*\) Open a folder'
open $music/many; waits list '100 songs'; click $(row 7); key Down Down; waits list '\|3 102 .*\|\*9 108 '; key Home; waits list '\|1 100 '; key Up; waits list '\|\*8 107 '
open $music/seven; waits list '7 songs, 7:00'; click $(row 2); key x; waits "" ' Playing '; key c; waits "" ' Paused '; twice $(row 2); waits "" ' Playing '; key c; waits "" ' Paused '

# One song, down and up again, while the button is still down. The song that is on stays on.
sleep 0.5; hold 2; over 3;      order "1 a" "2 c" "*3 b" "4 d" "5 e" "6 f" "7 g"
over 6;                         order "1 a" "2 c" "3 d" "4 e" "5 f" "*6 b" "7 g"
over 1;                         order "*1 b" "2 a" "3 c" "4 d" "5 e" "6 f" "7 g"
over 4; drop;                   order "1 a" "2 c" "3 d" "*4 b" "5 e" "6 f" "7 g"; waits song '^song 4 of 7: b$'; waits "" ' Paused '
# After it was let go, the mouse moves nothing.
over 7; sleep 0.2;              order "1 a" "2 c" "3 d" "*4 b" "5 e" "6 f" "7 g"
# A song that wasn't selected is dragged alone.
hold 1; over 2; drop;           order "1 c" "*2 a" "3 d" "4 b" "5 e" "6 f" "7 g"
# Several keep their distance, whichever of them is held, and stop together at the ends.
with ctrl 4; hold 2; over 3;    order "1 c" "2 d" "*3 a" "4 e" "*5 b" "6 f" "7 g"
over 7;                         order "1 c" "2 d" "3 e" "4 f" "*5 a" "6 g" "*7 b"
over 1; drop;                   order "*1 a" "2 c" "*3 b" "4 d" "5 e" "6 f" "7 g"
# A click on one of them selects only that one, once the button is let go.
hold 3;                         order "*1 a" "2 c" "*3 b" "4 d" "5 e" "6 f" "7 g"
drop;                           order "1 a" "2 c" "*3 b" "4 d" "5 e" "6 f" "7 g"
# A hand that slips a little drags nothing, also over the line between two rows.
set -- $(row 4); xdotool mousemove --window "$window" $1 $(($2 + 17)) mousedown 1; sleep 0.05; xdotool mousemove --window "$window" $1 $(($2 + 23)); sleep 0.1; drop
order "1 a" "2 c" "3 b" "*4 d" "5 e" "6 f" "7 g"
twice $(row 6);                 waits song '^song 6 of 7: f$'; waits "" ' Playing '; key c
# With Ctrl, a song that is no longer selected drags nothing, and one that now is takes the others along.
with ctrl 6;                    order "1 a" "2 c" "3 b" "4 d" "5 e" "6 f" "7 g"
xdotool keydown ctrl; hold 2; over 3; drop; xdotool keyup ctrl; order "1 a" "2 b" "*3 c" "4 d" "5 e" "6 f" "7 g"
# Taken out, or no longer selected, while it is held.
hold 3; over 4; key Escape; over 6; drop; order "1 a" "2 b" "3 d" "4 c" "5 e" "6 f" "7 g"
hold 4; over 5; key Delete; over 1; drop; order "1 a" "2 b" "3 d" "4 e" "5 f" "6 g"
hold 2; key m; over 4; drop; key Escape; order "1 a" "*2 b" "3 d" "4 e" "5 f" "6 g"
# With shuffle on, what plays next stays as it was: only the list changes.
key s; hold 1; over 6; drop; key s; order "1 b" "2 d" "3 e" "4 f" "5 g" "*6 a"

# Escape closes that window too, and then Enter is for the list at once.
click $(row 3); key j; finder; key Escape Return; waits song '^song 3 of 6: e$'; key c; waits "" ' Paused '

# A long list scrolls while the mouse is under it or over it, and also stays still.
open $music/many; waits list '100 songs'
hold 3; over 9; sleep 0.5; drop
last list | grep -Eq '\|\*[0-9]+ 102 ' || fail "the dragged song isn't on screen: $(last list)"
place=$(last list | grep -oE '\|\*[0-9]+ 102 ' | tr -dc '0-9 ' | cut -d ' ' -f 1); [ "${place:-0}" -gt 12 ] || fail "the list did not scroll: $place"
hold 7; over -3; sleep 5; drop;  waits list '\|\*1 102 .*\|2 100 .*\|3 101 .*\|4 103 '
key Home; waits list '^list [^|]*\|\*1 '; click $(row 1); sleep 0.6; hold 1; over 2; key End; sleep 0.3; drop; key End; waits list '\|\*9[0-9] '; key Escape
key End; click $(row 7); sleep 0.6; hold 7; over 1; xdotool click 4 click 4; sleep 0.2; drop; waits list '\|\*88 199 '

# Dragged out of the window and let go there. SDL tells little of the mouse outside.
out() { eval "$(xdotool getwindowgeometry --shell "$window")"; xdotool mousemove $((X + $1)) $((Y + $2)); sleep 0.15; }
# A hand comes back in some moves, and then presses. SDL needs one of them to know where the mouse is.
back() { over 6; over 7; }
open $music/seven; waits list '7 songs, 7:00'; key x; waits "" ' Playing '
press 100 200; sleep 0.1; out 347 800; out 1000 900; out 347 850; xdotool mouseup 1; sleep 0.1; key c; waits "" '^30\.[0-9] Paused '
press 100 200; sleep 0.1; out -300 200; xdotool mouseup 1; waits "" '^0\.[0-9] Paused '
back; hold 2; out 300 480; out 900 540; xdotool mouseup 1; order "1 a" "2 c" "3 d" "4 e" "*5 b" "6 f" "7 g"
out 900 900; sleep 0.5; order "1 a" "2 c" "3 d" "4 e" "*5 b" "6 f" "7 g"
# After Delete, Shift and a click go on from the gap.
back; click $(row 3); key Delete; with shift 5; order "1 a" "2 c" "*3 e" "*4 b" "*5 f" "6 g"

with shift 1;                   order "*1 a" "*2 c" "*3 e" "4 b" "5 f" "6 g"
click $(row 4); key Delete; with shift 2; order "1 a" "*2 c" "*3 e" "4 f" "5 g"; with shift 1; order "*1 a" "*2 c" "*3 e" "4 f" "5 g"
open $music/seven; waits list '7 songs, 7:00'; click $(row 3); key Delete
# But not in another list, or once the songs were sorted.
click $(row 6); key Delete; key ctrl+r; click 300 25; with shift 2; order "1 f" "*2 e" "3 d" "4 b" "5 a"
key ctrl+z Escape; click $(row 5); key Delete; click $folder; waits list 'Play the 7 songs'; click $(row 1); waits list '7 songs, 7:00'
back; with shift 2;             order "1 a" "*2 b" "3 c" "4 d" "5 e" "6 f" "7 g"

# A jump from the window for finding a song counts as a click, also after a gap. After Delete it is always the gap.
click $(row 2); key j; finder; key g; waits finder 'Find g'; key Return; waits finder '^finder$'; with shift 5; order "1 a" "2 b" "3 c" "4 d" "*5 e" "*6 f" "*7 g"
click $(row 3); key Delete; key j; finder; key g; waits finder 'Find g'; key Return; waits finder '^finder$'; with shift 5; order "1 a" "2 b" "3 d" "4 e" "*5 f" "*6 g"
click $(row 4); with ctrl 2; with ctrl 2; key Delete; with shift 5; order "1 a" "2 b" "3 d" "*4 f" "*5 g"
# A menu that was opened from the list leaves the arrow keys to it.
click $(row 2); key m; waits list 'What to do'; key Escape; waits list '^list .5 songs'; key Down; order "1 a" "2 b" "*3 d" "4 f" "5 g"

# While somebody scrolls the list, it doesn't go to the next song by itself. After a key for the player it does.
open $music/many; waits list '100 songs'; key x; waits "" ' Playing '; press 620 200; sleep 0.1; drop; key End; waits list '\|100 199 '; key ctrl+a Escape alt+Down; waits song '^song 2 '; sleep 0.3; waits list '\|100 199 '
key b; waits song '^song 3 '; waits list '\|3 102 '

# In a window of its own, and in a skin.
open $music/seven; waits list '7 songs, 7:00'
key ctrl+shift+d; waits dock '^dock [0-9]'
for _ in $(seq 60); do list=$(in_sight '^Rattleamp playlist$'); [[ $list =~ ^[0-9]+$ ]] && break; sleep 0.05; done
own() { xdotool mousemove --window "$list" 300 $((43 + 38 * $1)); sleep 0.08; }
own 2; xdotool mousedown 1; own 5; drop; order "1 a" "2 c" "3 d" "4 e" "*5 b" "6 f" "7 g"

# The folders: Up and Down choose, and Enter does what a click does. The volume stays.
open $music/top
waits list 'Play everything, with the folders inside.*A.*B.*C'
key Down Return;                waits list 'Up one folder.*Play the 2 songs here'
key Up Return;                  waits list '^list \(top\)'; key Return; waits list 'Up one folder.*Play the 2 songs here'
click $(row 6); key Up Return; waits list '^list \(top\)'; key Return; waits list 'Up one folder.*Play the 2 songs here'
key End Return;                 waits list '^list \(inner\)'; key Return; waits list '^list \(1 song'; waits song '^song 1 of 1: i$'
key c; waits "" ' Paused at volume 100 '
click $folder; waits list '^list \(inner\)'; key Escape; waits list '^list \(1 song'

[ $failed = 0 ] && echo "Reorder: all tests passed."
exit $failed
