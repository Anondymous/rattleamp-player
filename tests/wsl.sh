#!/bin/bash
# The windows on a desktop that is as odd as the one in WSL ("tests/wsl desktop.c" says how).
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh
command -v xwininfo > /dev/null || { echo "The tests need xwininfo. See README.md." >&2; exit 1; }

music=build/tests/wsl
rm -rf $music
mkdir -p $music/{songs,home/skins}
export HOME=$PWD/$music/home
for n in $(seq 80); do ln build/tests/long/minute.mp3 "$music/songs/$n.mp3"; done
gcc -std=gnu11 -O2 -Wall -Wextra -Werror -o $music/desktop "tests/wsl desktop.c" -lX11 || exit 1
$music/desktop > $music/seen &
desktop=$!
trap 'kill $player $desktop $screen 2> /dev/null' EXIT
until xprop -root _NET_SUPPORTING_WM_CHECK | grep -q '#'; do sleep 0.1; done

key() { xdotool key --delay 40 "$@"; }
# at WINDOW: sets X, Y, WIDTH and HEIGHT. (xdotool counts the desktop's own window twice.)
at() {
  eval "$(xwininfo -id "$1" 2> /dev/null | sed -n 's/^ *Absolute upper-left \([XY]\): */\1=/p; s/^ *Width: /WIDTH=/p; s/^ *Height: /HEIGHT=/p')"
}
list_window() { in_sight '^Rattleamp playlist$'; }
# find_list: sets `list` to the list's window, once it is there.
find_list() { for _ in $(seq 60); do list=$(list_window); [[ $list =~ ^[0-9]+$ ]] && return; sleep 0.05; done; fail "the list has no window"; }
# is WINDOW X Y WIDTH HEIGHT WHAT: until it is there.
is() {
  for _ in $(seq 60); do at "$1"; [ "$X $Y $WIDTH $HEIGHT" = "$2 $3 $4 $5" ] && return; sleep 0.05; done
  fail "$6: it is at $X,$Y with $WIDTH by $HEIGHT, not $2,$3 with $4 by $5"
}
# The button stays down after `drag_to`.
drag_to() {
  xdotool mousemove $(($1 - 3)) $(($2 - 3)); sleep 0.1; xdotool mousemove $1 $2; sleep 0.1; xdotool mousedown 1
  for i in $(seq 12); do xdotool mousemove $(($1 + ($3 - $1) * i / 12)) $(($2 + ($4 - $2) * i / 12)); sleep 0.02; done
}
drag() { drag_to "$@"; xdotool mouseup 1; sleep 0.2; }

start $music/songs; waits list '80 songs'; at "$window"; x=$X; y=$Y
# Hiding and showing the list leaves the player where it is.
for _ in 1 2; do
  click $list_switch; waits dock ' closed'; is $window $x $y 724 304 "after hiding the list"
  click $list_switch; waits dock ' open';    is $window $x $y 724 718 "after showing the list"
done
key ctrl+w; waits look ' at 724x64$'; is $window $x $y 724 64 "in mini mode"; key ctrl+w; waits look ' at 724x718$'; is $window $x $y 724 718 "after mini mode"

# Pulled off, the list stays under the mouse, and the player where it was.
drag_to $((x + 300)) $((y + 324)) $((x + 500)) $((y + 404)); find_list
is $list $((x + 200)) $((y + 384)) 724 414 "while it is being pulled"
xdotool mousemove $((x - 100)) $((y + 600)); is $list $((x - 400)) $((y + 580)) 724 414 "pulled further"
xdotool mouseup 1; waits dock "^dock $((x - 400)),$((y + 580)) open"; is $window $x $y 724 304 "the player, after that"
sleep 0.4; is $list $((x - 400)) $((y + 580)) 724 414 "let go"
# By its bar it goes anywhere, and docks at the right, at the left, and under the player.
drag $((x - 100)) $((y + 600)) $((x - 150)) $((y + 650)); is $list $((x - 450)) $((y + 630)) 724 414 "dragged by its bar"; waits dock "^dock $((x - 450)),$((y + 630)) "
drag $((x - 150)) $((y + 650)) $((x + 724 + 300 + 15)) $((y + 20 - 9)); is $list $((x + 724)) $y 724 414 "docked at the right"
drag $((x + 200)) $((y + 20)) $((x + 160)) $((y + 80)); x=$((x - 40)); y=$((y + 60)); is $window $x $y 724 304 "the player, dragged"; is $list $((x + 724)) $y 724 414 "it goes with the player"
# The list goes along while the player is still held, and not only once it is let go.
drag_to $((x + 200)) $((y + 20)) $((x + 240)) $((y - 40)); is $window $((x + 40)) $((y - 60)) 724 304 "the player, held"; is $list $((x + 40 + 724)) $((y - 60)) 724 414 "beside the held player"
xdotool mousemove $((x + 200)) $((y + 20)); is $window $x $y 724 304 "the player, dragged back"; is $list $((x + 724)) $y 724 414 "back with the player"
# Held still where the list can't be, past the right edge, it stays docked.
xdotool mousemove 1960 $((y + 20)); is $window 1760 $y 724 304 "the player, near the right edge"; sleep 0.6
xdotool mousemove $((x + 200)) $((y + 20)); is $window $x $y 724 304 "the player, back from the right edge"
xdotool mousemove $((x + 330)) $((y + 20)); is $list $((x + 854)) $y 724 414 "still beside the player after the right edge"; xdotool mousemove $((x + 200)) $((y + 20))
xdotool mouseup 1; sleep 0.6; is $window $x $y 724 304 "the player, let go"; is $list $((x + 724)) $y 724 414 "with the player that was let go"
drag $((x + 724 + 300)) $((y + 20)) $((x - 724 + 300 + 11)) $((y + 20 + 8)); is $list $((x - 724)) $y 724 414 "docked at the left"
# The list's shadow lies over the player's keys at its side, and must not take their clicks.
xdotool mousemove $((x + 17)) $((y + 25)) click 1; waits list '^list \(What to do\)'; key Escape; waits list '^list \(80 songs'
drag $((x - 724 + 300)) $((y + 20)) $((x + 300 - 8)) $((y + 324 + 14)); waits dock '^dock under open$'; is $window $x $y 724 718 "docked under the player"
[ -z "$(list_window)" ] || fail "docked, the list still has a window"
# Pulled near an edge it jumps to its place before it is let go, and off again when it is pulled on. Nothing of that is needed exactly.
drag_to $((x + 300)) $((y + 324)) $((x + 724 + 300 + 50)) $((y + 20 + 100)); find_list; is $list $((x + 724)) $y 724 414 "pulled near the right side"
xdotool mousemove $((x + 724 + 300 + 90)) $((y + 20 + 100)); is $list $((x + 724 + 90)) $((y + 100)) 724 414 "pulled on"
xdotool mousemove $((x + 724 + 300 - 50)) $((y + 20 - 120)); is $list $((x + 724)) $y 724 414 "back at the right side"; xdotool mouseup 1; waits dock "^dock $((x + 724)),$y open"; sleep 0.4; is $list $((x + 724)) $y 724 414 "let go there"
# Dropped as roughly, it docks too, and further away it doesn't.
drag $((x + 724 + 300)) $((y + 20)) $((x + 724 + 300 + 85)) $((y + 20)); is $list $((x + 724 + 85)) $y 724 414 "dropped too far away"
drag $((x + 724 + 300 + 85)) $((y + 20)) $((x + 300 - 200)) $((y + 324 + 50)); waits dock '^dock under open$'; is $window $x $y 724 718 "dropped roughly under the player"
# However often it was docked before, it jumps to its place before it is let go, at 50 pixels from there and not yet at 60.
from="$((x + 300)) $((y + 324))"
for round in 1 2 3; do
  drag_to $from $((x + 1500)) $((y + 500)); find_list
  xdotool mousemove $((x + 1024 + 60)) $((y + 20 + 30)); is $list $((x + 724 + 60)) $((y + 30)) 724 414 "round $round, not yet at the right side"
  xdotool mousemove $((x + 1024 + 50)) $((y + 20 + 30)); is $list $((x + 724)) $y 724 414 "round $round, held near the right side"
  xdotool mouseup 1; waits dock "^dock $((x + 724)),$y open"; sleep 0.4
  drag_to $((x + 1024)) $((y + 20)) $((x + 1500)) $((y + 500))
  xdotool mousemove $((x + 300 + 30)) $((y + 324 + 60)); is $list $((x + 30)) $((y + 304 + 60)) 724 414 "round $round, not yet under the player"
  xdotool mousemove $((x + 300 + 30)) $((y + 324 + 50)); is $list $x $((y + 304)) 724 414 "round $round, held near its place under the player"
  xdotool mouseup 1; waits dock '^dock under open$'; is $window $x $y 724 718 "round $round, docked under the player"
done
# Larger by its corner, in both places.
drag $((x + 712)) $((y + 706)) $((x + 712)) $((y + 706 + 38 * 3)); is $window $x $y 724 832 "made taller"; waits dock '^dock under open 724x528$'
key ctrl+shift+d; find_list; waits dock "^dock $((x + 724)),$y open"; is $list $((x + 724)) $y 724 528 "undocked with a key"
drag $((x + 724 + 712)) $((y + 516)) $((x + 724 + 712 + 72)) $((y + 516 - 38 * 3)); is $list $((x + 724)) $y 796 414 "wider and less tall"

# The wheel is for the part that was clicked last, also if that was on a title bar.
xdotool mousemove $((x + 300)) $((y + 20)) click 1; sleep 0.2; xdotool mousemove $((x + 1100)) $((y + 200)) click --repeat 3 --delay 30 5; waits "" ' at volume 85 '
xdotool click --repeat 30 --delay 5 4; waits "" ' at volume 100 '; xdotool click --repeat 30 --delay 5 5; waits "" ' at volume 0 '; xdotool click --repeat 22 --delay 5 4; waits "" ' at volume 100 '
xdotool mousemove $((x + 1100)) $((y + 20)) click 1; sleep 0.2; xdotool click --repeat 2 --delay 30 5; waits list '\|7 7 '; waits "" ' at volume 100 '
# Coming back from another program with a click on the player, the list gets the keyboard, but the wheel is for the player.
xdotool windowfocus "$(xwininfo -root | sed -n 's/.*Window id: \(0x[0-9a-f]*\).*/\1/p')"; sleep 0.2; xdotool mousemove $((x + 300)) $((y + 20)) click 1; sleep 0.3; xdotool click 5; waits "" ' at volume 95 '; xdotool click 4; waits "" ' at volume 100 '
# The list goes when the player is minimized, and comes back with it.
click $minimize; for _ in $(seq 40); do [ -z "$(list_window)" ] && break; sleep 0.05; done; [ -z "$(list_window)" ] || fail "the list stayed when the player was minimized"
sleep 0.5; [ -z "$(list_window)" ] || fail "the list came back by itself"
xdotool windowactivate "$window" 2> /dev/null; for _ in $(seq 40); do list=$(list_window); [ -n "$list" ] && break; sleep 0.05; done
is "$list" $((x + 724)) $y 796 414 "back after minimizing"; is $window $x $y 724 304 "the player, back after minimizing"
key ctrl+shift+d; waits dock '^dock under open'
xdotool mousemove $((x + 300)) $((y + 20)) click 1; sleep 0.2; xdotool click 5; waits "" ' at volume 95 '
xdotool mousemove $((x + 300)) $((y + 450)) click 1; sleep 0.2; xdotool click 5; waits list '\|10 10 '; waits "" ' at volume 95 '

# The window for finding a song: the mouse works in it, letters are always typed, and Enter plays, closes it, and shows the song.
key j; finder; at "$finder"; [ "$WIDTH $X" = "724 $((x + 48))" ] || fail "the window for finding a song is at $X"
xdotool type --delay 30 7; waits finder '\(17 of 80\).*Find 7\|7 7  <\|17 17 '
xdotool mousemove $((X + 300)) $((Y + 131 + 38 * 3)) click 1; waits finder '\|27 27  <'
xdotool click 5; waits finder 'Find 7\|37 37 '; xdotool click 4; waits finder 'Find 7\|7 7 '
key alt+q; waits finder 'Number 1 in the queue.*\|27 27 \[1\] <'; key alt+q; waits finder 'Out of the queue'
set -- $queue_key; xdotool mousemove $((X + $1)) $((Y + $2)) click 1; waits finder 'Number 1 in the queue'; key alt+q; waits finder 'Out of the queue'
# Ctrl and A selects what was typed, and the next letter replaces it. After a click on the playlist it is for that.
key ctrl+a; waits finder 'Find 7 \(selected\)'; key 5; waits finder '\(17 of 80\).*Find 5\|'; key ctrl+a BackSpace; waits finder '\(80 of 80\).*Find \|'
xdotool mousemove $((x + 740)) $((y + 100)) click 1; sleep 0.1; xdotool mousemove $((x + 20)) $((y + 705)) click 1; key ctrl+a; waits list '^list \(80 songs selected\).*\|\*10 10 .*\|\*16 16 '; key Escape
at "$finder"; xdotool mousemove $((X + 300)) $((Y + 104)) click 1; key 7; waits finder '\(17 of 80\).*Find 7\|'
key 2; waits finder '\(1 of 80\).*Find 72\|72 72  <'
key Return; waits song '^song 72 '; waits "" ' Playing '; waits finder '^finder$'; waits list '\|\*72 72 '
for _ in $(seq 40); do [ -z "$(in_sight '^Jump to file$')" ] && break; sleep 0.05; done
[ -z "$(in_sight '^Jump to file$')" ] || fail "Enter left the window for finding a song open"
key c; waits "" ' Paused '
# Also if that song was on already, and the list had been scrolled away or showed something else.
key Home; waits list '\|1 1 '; key j; finder; key 7 2 Return; waits finder '^finder$'; waits list '\|\*72 72 '
sleep 0.5; click $folder; waits list 'Play the 80 songs'; key Escape j; finder; key 7 2 Return; waits list '\|\*72 72 '

# Opened again right after it closed, it gets all that is typed.
for word in 11 22 33 44; do key j; finder; xdotool type --delay 0 $word; key Return; waits song "^song $word "; waits finder '^finder$'; done
# Clicked while that window is still ending, the player keeps the keyboard.
for _ in 1 2 3; do key j; finder; key Escape; waits finder '^finder$'; xdotool mousemove $((x + 300)) $((y + 20)) click 1; sleep 1; key Home; waits list '\|1 1 '; key End; waits list '\|80 80 '; done
# With another look, a pulled off list gets another window.
key ctrl+shift+d; find_list; key k Down Escape; waits look '^look Plain at 825x348$'; sleep 0.5; find_list; is $list $((x + 825)) $y 900 696 "the list with a skin"
key k Up Escape; waits look '^look Rattleamp.s own look'; sleep 0.5
# No window took its time to close where that could be seen.
[ ! -s $music/seen ] || fail "$(sort $music/seen | uniq -c)"

# The same at the right side, where the player's X is.
start $music/songs; waits list '80 songs'; at "$window"; x=$X; y=$Y
drag $((x + 300)) $((y + 324)) $((x + 724 + 300 + 15)) $((y + 20 - 9)); find_list; is $list $((x + 724)) $y 724 414 "docked at the right again"
click 705 25; ends 50 || fail "the X doesn't work beside the list"

[ $failed = 0 ] && echo "WSL: all tests passed."
exit $failed
