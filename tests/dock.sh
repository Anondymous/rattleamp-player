#!/bin/bash
# The list in a window of its own: pulling it off, docking it, making it larger, and both windows at work.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh
for tool in import openbox xprop; do command -v $tool > /dev/null || { echo "The tests need $tool. See README.md." >&2; exit 1; }; done

rm -rf build/tests/dock
mkdir -p build/tests/dock/{songs,home/skins}
music=build/tests/dock
export HOME=$PWD/$music/home
cp build/tests/skins/flat.wsz "$HOME/skins/"
for n in $(seq 80); do ln build/tests/long/minute.mp3 "$music/songs/$n.mp3"; done
key() { xdotool key --delay 40 "$@"; }

# Moving windows needs a desktop. Its own corners must not do anything.
openbox --sm-disable 2> /dev/null &
desktop=$!
trap 'kill $player $desktop $screen 2> /dev/null' EXIT
# It says who it is before it is ready, and what windows there are only after.
until xprop -root _NET_CLIENT_LIST | grep -q 'window id'; do sleep 0.1; done

# at WINDOW: sets X, Y, WIDTH and HEIGHT.
at() { eval "$(xdotool getwindowgeometry --shell "$1")"; }
list_window() { in_sight '^Rattleamp playlist$'; }
# at_list: `at` for the list's window, once there is just one: it can open a moment after the player said so, and one
# that closes can be seen a moment longer. Sets `list` too.
at_list() {
  for _ in $(seq 60); do list=$(list_window); [[ $list =~ ^[0-9]+$ ]] && at "$list" && return; sleep 0.05; done
  fail "the list has no window, or more than one: $list"
}
color() { import -silent -window "$1" -crop "1x1+$2+$3" -depth 8 rgb:- 2> /dev/null | od -An -tu1 | xargs; }
# becomes WINDOW X Y COLOR WHAT
becomes() {
  for _ in $(seq 60); do [ "$(color $1 $2 $3)" = "$4" ] && return; sleep 0.05; done
  fail "$5: the color at $2, $3 is $(color $1 $2 $3), not $4"
}
# drag X Y X Y: from one place on the screen to another. Without the last step, the button stays down.
drag_to() {
  # A hand arrives in many small moves, and then presses.
  xdotool mousemove $(($1 - 3)) $(($2 - 3)); sleep 0.1; xdotool mousemove $1 $2; sleep 0.1; xdotool mousedown 1
  for i in $(seq 12); do xdotool mousemove $(($1 + ($3 - $1) * i / 12)) $(($2 + ($4 - $2) * i / 12)); sleep 0.02; done
}
# The player asks for the button now and then, so a new press right away looks like the same one. No hand is that fast.
drag() { drag_to "$@"; xdotool mouseup 1; sleep 0.2; }
# lands X Y WIDTH HEIGHT WHAT: until the list's window is there.
lands() {
  for _ in $(seq 60); do
    list=$(list_window); [[ $list =~ ^[0-9]+$ ]] && at "$list" && [ "$X $Y $WIDTH $HEIGHT" = "$1 $2 $3 $4" ] && return
    sleep 0.05
  done
  fail "$5: the list is at $X,$Y with $WIDTH by $HEIGHT, not $1,$2 with $3 by $4"
}
one_window() { for _ in $(seq 40); do [ -z "$(list_window)" ] && return; sleep 0.05; done; fail "$1: the list still has a window"; }

start $music/songs; xdotool windowfocus --sync "$window"
waits list '80 songs'
xdotool windowmove --sync "$window" 400 300; at "$window"; x=$X; y=$Y
# A small pull at its bar does nothing. A larger one takes the list along.
drag $((x + 300)) $((y + 324)) $((x + 315)) $((y + 338)); sleep 0.6; one_window "a small pull"
drag_to $((x + 300)) $((y + 324)) $((x + 200)) $((y + 813))
lands $((x - 100)) $((y + 304 + 489)) 724 414 "while it is being pulled"
xdotool mouseup 1;              waits dock "^dock $((x - 100)),$((y + 793)) open 724x414\$"
waits look ' at 724x304$'
at "$window"; [ "$X $Y $WIDTH $HEIGHT" = "$x $y 724 304" ] || fail "the player is at $X,$Y with $WIDTH by $HEIGHT"
sleep 0.6; [ -n "$(list_window)" ] || fail "the list went back by itself"
# Clicks and keys work in both windows. The third row, the key for the next song, and the list's own keys.
xdotool mousemove --window "$list" 300 157 click --repeat 2 --delay 50 1; waits song '^song 3 '; waits "" ' Playing '
click $next;                    waits song '^song 4 '
xdotool windowfocus --sync "$list"; key b; waits song '^song 5 '; key c; waits "" ' Paused '
key j; finder; xdotool type --delay 40 "77"; waits finder '\|77 77 '; key Return; waits song '^song 77 '
xdotool mousemove --window "$list" 300 157 click 1 click 5 click 5; waits list '\|79 79 '
key x;                          waits "" ' Playing '
# Drawn in its own window: the case, the gold row and the player's screen, each where it belongs.
xdotool mousemove --window "$list" 300 80 click 4 click 4 click 4 click 4 click 4 click 4; waits list '\|56 56 '
becomes "$list" 300 20 "198 182 147" "the case of the list"
xdotool mousemove --window "$list" 300 157 click --repeat 2 --delay 50 1; key Escape; becomes "$list" 600 142 "217 165 91" "the row of the song that is on"
becomes "$window" 500 110 "170 183 143" "the player's screen"
becomes "$window" 300 296 "198 182 147" "the case under the player's keys"

# It moves by its bar. Near its place it docks, and else it stays.
at "$list"; drag $((X + 200)) $((Y + 20)) $((x + 200)) $((y + 304 + 20 + 90)); sleep 0.8
[ -n "$(list_window)" ] || fail "it docked from 90 pixels away"
at "$list"; drag $((X + 200)) $((Y + 20)) $((x + 200 + 12)) $((y + 304 + 20 - 10))
waits dock '^dock under open$'; one_window "docking"; waits look ' at 724x718$'
at "$window"; [ "$X $Y" = "$x $y" ] || fail "docking moved the player to $X,$Y"
# So does moving the player to it.
key ctrl+shift+d;               waits dock "^dock $((x + 724)),$y open"
lands $((x + 724)) $y 724 414 "undocked with a key"
at "$list"; drag $((X + 200)) $((Y + 20)) $((X + 200)) $((Y + 720)); sleep 0.8; at "$list"; lx=$X; ly=$Y
drag $((x + 200)) $((y + 20)) $((lx + 200 - 10)) $((ly - 304 + 20 + 12)); waits dock '^dock under open$'
key ctrl+shift+d ctrl+shift+d;  waits dock '^dock under open$'; one_window "docked with a key"
xdotool windowmove --sync "$window" 400 300; sleep 0.3

# Larger: docked only taller, and apart also wider. It keeps its rows and its place in the list.
key ctrl+n ctrl+z; key x
start $music/songs; xdotool windowfocus --sync "$window"; waits list '80 songs'
xdotool windowmove --sync "$window" 100 200; sleep 0.3; at "$window"; x=$X; y=$Y
drag $((x + 712)) $((y + 706)) $((x + 812)) $((y + 706 + 38 * 5 + 10)); waits dock '^dock under open 724x604$'; waits look ' at 724x908$'
waits list '\|12 12 1:00$'
drag $((x + 712)) $((y + 896)) $((x + 712)) $((y + 300)); waits dock '^dock under open 724x262$'; waits list '\|3 3 1:00$'
drag $((x + 712)) $((y + 554)) $((x + 712)) $((y + 554 + 38 * 4)); waits dock '^dock under open$'
key ctrl+shift+d; lands $((x + 724)) $y 724 414 "undocked"
at "$list"; drag $((X + 712)) $((Y + 402)) $((X + 712 - 300)) $((Y + 402 + 38 * 20)); waits dock 'open 724x1174$'; waits list '\|27 27 1:00$'
at "$list"; drag $((X + 200)) $((Y + 20)) 210 60; sleep 0.6; at "$list"
drag $((X + 712)) $((Y + 1162)) $((X + 712 + 24 * 10)) $((Y + 1162 + 1000)); waits dock 'open 964x2124$'; lands $X $Y 964 2124 "as tall as the screen has room for"
becomes "$list" 900 1400 "39 31 23" "the wider list"
# Back under the player it is only as wide as that, and only so tall that the window fits on the screen. The
# width comes back.
key ctrl+shift+d;               waits dock '^dock under open 724x1896$'
key ctrl+shift+d;               waits dock 'open 964x1896$'
at_list; drag $((X + 952)) $((Y + 1884)) $((X + 952)) $((Y + 1884 - 38 * 5)); waits dock 'open 964x1706$'
at_list; drag $((X + 200)) $((Y + 20)) 210 60; waits dock '^dock 10,40 '
# The player goes beside it, so that neither covers the other.
xdotool windowmove --sync "$window" 1200 200; sleep 0.3
# As a bar, hidden, and back where it was. Hiding the player hides both.
key ctrl+shift+w;               waits dock ' bar 964x46$'
key ctrl+shift+w;               waits dock ' open 964x1706$'
place=$(last dock)
key alt+e;                      waits dock ' closed '; one_window "hidden"
key j; finder; key Escape;      waits dock ' closed '
key alt+e;                      waits dock ' open '; [ "$(last dock)" = "$place" ] || fail "it came back at $(last dock), not $place"
key Escape
at_list; xdotool mousemove --window "$list" $((964 - 27)) 25 click 1; waits dock ' closed '
click $list_switch;                   waits dock ' open '
click $minimize;                   one_window "minimized"; sleep 0.5 # The desktop needs a moment to finish.
xdotool windowmap "$window"; xdotool windowactivate --sync "$window" 2> /dev/null; for _ in $(seq 40); do [ -n "$(list_window)" ] && break; sleep 0.1; done
[ -n "$(list_window)" ] || fail "the list did not come back with the player"

# Beside the player it docks flush, on either side, and then goes where the player goes.
start $music/songs; xdotool windowfocus --sync "$window"; waits list '80 songs'
xdotool windowmove --sync "$window" 900 300; sleep 0.3; at "$window"; x=$X; y=$Y
drag $((x + 300)) $((y + 324)) $((x + 300 + 724 + 15)) $((y + 20 - 12)); lands $((x + 724)) $y 724 414 "dropped near the right side"
xdotool windowmove --sync "$window" 700 500; lands $((700 + 724)) 500 724 414 "after the player moved"
drag 900 520 1000 400;          lands $((800 + 724)) 380 724 414 "after the player was dragged"
key ctrl+w;                     one_window "beside mini mode"; key ctrl+w; lands $((800 + 724)) 380 724 414 "after mini mode"
click $minimize;                one_window "minimized beside it"; sleep 0.5
xdotool windowmap "$window"; xdotool windowactivate --sync "$window" 2> /dev/null; lands $((800 + 724)) 380 724 414 "after minimizing"
# If the desktop puts it a little elsewhere, it is sent back once. If that happens again, it stays there.
for _ in 1 2; do xdotool windowmove --sync "$(list_window)" $((800 + 724 + 7)) 380; sleep 0.8; done
lands $((800 + 724 + 7)) 380 724 414 "put elsewhere twice"
xdotool mousemove $((1531 + 300)) $((380 + 157)) click --repeat 2 --delay 50 1; waits song '^song 3 '; sleep 0.5
lands $((800 + 724 + 7)) 380 724 414 "a click in it"
drag 900 400 850 450;           lands $((750 + 724)) 430 724 414 "after the desktop had moved it"
# Dragged away it is free, and stays where it is.
at_list; drag $((X + 300)) $((Y + 20)) $((X + 300)) $((Y + 520)); sleep 0.8; at_list; lx=$X; ly=$Y
xdotool windowmove --sync "$window" 900 300; sleep 0.8; lands $lx $ly 724 414 "on its own"
drag $((lx + 300)) $((ly + 20)) $((900 - 724 + 300 - 10)) $((300 + 20 + 9)); lands $((900 - 724)) 300 724 414 "dropped near the left side"
at_list; drag $((X + 712)) $((Y + 402)) $((X + 712 + 72)) $((Y + 402)); lands $((900 - 796)) 300 796 414 "wider at the left side"
# An open popup gets the clicks on what it covers, and not the list's bar.
at_list; drag $((X + 784)) $((Y + 402)) $((X + 712)) $((Y + 100)); waits dock ' open 724x262$'; at_list
key ctrl+r; waits list '\|\*78 3 '
xdotool mousemove $((X + 307)) $((Y + 228)) click 1; waits popup Sort; xdotool mousemove $((X + 307)) $((Y + 97)); waits popup 'Sort by title'
xdotool mousemove $((X + 500)) $((Y + 20)) click 1; waits popup '^popup$'; sleep 0.3; waits list '\|\*3 3 .*\|4 4 '
xdotool mousemove $((X + 136)) $((Y + 228)) click 1; waits popup Crop; xdotool mousemove $((X + 136)) $((Y + 35)); waits popup 'Remove missing'
xdotool mousemove $((X + 400)) $((Y + 20)) click 1; waits list 'No (files|song)'
at_list; drag $((X + 300)) $((Y + 20)) $((X + 300)) $((Y + 220)); lands $X $((Y + 200)) 724 262 "dragged after the popup"
key ctrl+shift+d;               waits dock '^dock under open 724x262$'

start $music/songs; xdotool windowfocus --sync "$window"; waits list '80 songs'
xdotool windowmove --sync "$window" 100 200; sleep 0.3; key ctrl+shift+d; at_list
drag $((X + 712)) $((Y + 402)) $((X + 712 + 240)) $((Y + 402 + 38 * 34)); waits dock 'open 964x1706$'
at_list; drag $((X + 200)) $((Y + 20)) 210 60; waits dock '^dock 10,40 '
xdotool windowmove --sync "$window" 1200 200; sleep 0.3
# With a skin: about as large, in the skin's own steps. All its pieces are there.
of() { grep "^$1 " build/tests/skins/colors.txt | cut -d ' ' -f 2-; }
# shows X Y PART: in the list's window, in the skin's own pixels.
shows() { at_list; becomes "$list" $(($1 * 3 + 1)) $(($2 * 3 + 1)) "$(of $3)" "$3"; }
xdotool windowfocus --sync "$window"
key k Down Down Escape;         waits look '^look flat at 825x348$'; waits dock 'open 1050x2001$'
shows 1 1 list_top_left;        shows 26 1 list_top;       shows 124 1 list_top;      shows 126 1 list_title; shows 224 1 list_title
shows 226 1 list_top;           shows 324 1 list_top;      shows 326 1 list_top_right; shows 1 300 list_left; shows 331 300 list_right
shows 336 21 list_knob;         shows 1 630 list_bottom_left; shows 126 630 list_bottom; shows 199 666 list_bottom; shows 201 630 list_bottom_right
at "$list"; xdotool mousemove $((X + 1050 - 10)) $((Y + 12)) mousedown 1; shows 340 4 list_close_down; xdotool mousemove $((X + 500)) $((Y + 500)) mouseup 1
at "$list"; xdotool mousemove $((X + 1050 - 57)) $((Y + 12)) mousedown 1; shows 330 4 list_shade_down; xdotool mouseup 1
waits dock ' bar 1050x42$'
shows 1 1 list_bar_left;        shows 200 12 list_bar;     shows 301 12 list_bar_right
shows 6 5 letter_1_1 # "1. 1"
at "$list"; xdotool mousemove $((X + 1050 - 57)) $((Y + 12)) mousedown 1; shows 330 4 list_whole_down; xdotool mouseup 1; waits dock ' open '
becomes "$window" $((243 * 3 + 1)) $((59 * 3 + 1)) "$(of list_lit)" "PL"
click $((250 * 3)) $((63 * 3)); waits dock ' closed '
becomes "$window" $((243 * 3 + 1)) $((59 * 3 + 1)) "$(of list_unlit)" "PL"
click $((250 * 3)) $((63 * 3)); waits dock ' open '
# The scroll bar and the keys at the right end moved along.
at_list; xdotool mousemove $((X + 338 * 3)) $((Y + 624 * 3)) click 1; waits list '\|80 80 '
at_list; xdotool mousemove $((X + (75 + 240) * 3)) $((Y + 644 * 3)) click 1; waits popup 'New Save Load'; key Escape; waits popup '^popup$'
# Pulled off by its title bar, and larger by its corner.
key ctrl+shift+d;               waits dock '^dock under open '
xdotool windowmove --sync "$window" 1200 10; sleep 0.3; at "$window"; drag $((X + 812)) $((Y + HEIGHT - 12)) $((X + 812)) $((Y + HEIGHT - 12 - 87 * 5)); at "$window"; waits look " at 825x$HEIGHT\$"; [ $HEIGHT -lt 1900 ] || fail "the corner did not make it smaller: $HEIGHT"
at "$window"; drag $((X + 300)) $((Y + 348 + 20)) $((X + 500)) $((Y + 348 + 220)); waits dock "^dock $((X + 200)),$((Y + 548)) open 1050x"

# Closing the player's window ends it, also with two windows.
key k Up Up Escape;             waits look '^look Rattleamp.s own look'
# The list came back as wide as it was, and a click on its corner leaves it so.
size=$(last dock); at_list; drag $((X + WIDTH - 12)) $((Y + HEIGHT - 12)) $((X + WIDTH - 12)) $((Y + HEIGHT - 12)); sleep 0.5
[ "$(last dock)" = "$size" ] || fail "a click on the corner made \"$size\" into \"$(last dock)\""
# Alt+F4 asks a window to close. For the list's window that only hides the list.
xdotool windowfocus --sync "$(list_window)"; key alt+F4; waits dock ' closed '; one_window "closed by the desktop"; sleep 0.5
kill -0 $player 2> /dev/null || fail "closing the list's window ended the player"
start $music/songs; xdotool windowfocus --sync "$window"; waits list '80 songs'
# While the player is a bar the list has more room. When it is whole again, the window still fits.
xdotool windowmove --sync "$window" 300 20; key ctrl+w; waits look " at 724x64\$"; key alt+e; waits look " at 724x478\$"; at "$window"; y=$Y; x=$X; drag $((x + 712)) $((y + HEIGHT - 12)) $((x + 712)) 2198; key ctrl+w
waits look ' at 724x[0-9]*$'; sleep 0.5; at "$window"; [ $HEIGHT -gt 2100 ] && [ $HEIGHT -le 2200 ] || fail "with the player whole again, the window is $HEIGHT high"
at "$window"; drag $((X + 712)) $((Y + HEIGHT - 12)) $((X + 712)) $((Y + 700))
# At the right end of the screen there is only room on the left.
xdotool windowmove --sync "$window" 1600 300; sleep 0.3; key ctrl+shift+d; waits dock '^dock 876,300 open'; key alt+e; waits dock ' closed '
key alt+e; waits dock ' open '; key ctrl+shift+d; waits dock '^dock under open'; one_window "docked again"
xdotool windowmove --sync "$window" 300 300; sleep 0.3; key ctrl+shift+d; waits dock '^dock [0-9]'
click $close;                   ends 50 || fail "the close key gave an error"
start $music/songs; xdotool windowfocus --sync "$window"; waits list '80 songs'
xdotool windowmove --sync "$window" 300 300; sleep 0.3; key ctrl+shift+d; waits dock '^dock [0-9]'
xdotool windowfocus --sync "$window"; key alt+F4; ends 50 || fail "closing the player's window gave an error"

# The player goes on if something reaches a window that is gone. SDL can do that by itself when one closes. Here the window
# is ended from outside.
start $music/songs; xdotool windowfocus --sync "$window"; waits list '80 songs'
xdotool windowmove --sync "$window" 300 300; sleep 0.3; key ctrl+shift+d; waits dock '^dock [0-9]'; at_list
xdotool windowclose "$list"; key Down Down; sleep 0.5; key x; waits "" ' Playing '
key c; waits "" ' Paused '
kill -9 $player # SDL would wait for that window for ever.

[ $failed = 0 ] && echo "Dock: all tests passed."
exit $failed
