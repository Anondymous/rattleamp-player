#!/bin/bash
# What takes the place of the songs in the list, the popup under other windows, and what the player says in its title line.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh
for tool in import openbox xprop; do command -v $tool > /dev/null || { echo "The tests need $tool. See README.md." >&2; exit 1; }; done

music=build/tests/panels
rm -rf $music
mkdir -p "$music/songs/An album" $music/home/playlists
export HOME=$PWD/$music/home RATTLEAMP_STAYS=1
for n in 1 2 3; do ln build/tests/long/minute.mp3 "$music/songs/$n.mp3"; done
ln build/tests/long/minute.mp3 "$music/songs/An album/4.mp3"
cp build/tests/damaged/text.mp3 "$music/songs/5.mp3"
# Playlist 10 has 1 song, 11 has 2, and so on, so that the count tells which one was opened.
for n in $(seq 10 29); do
  for _ in $(seq $((n - 9))); do echo "$PWD/$music/songs/1.mp3"; done > $music/home/playlists/$n.m3u
done
openbox --sm-disable 2> /dev/null &
desktop=$!
trap 'kill $player $desktop $screen 2> /dev/null' EXIT
# It says who it is before it is ready, and what windows there are only after.
until xprop -root _NET_CLIENT_LIST | grep -q 'window id'; do sleep 0.1; done
key() { xdotool key --delay 40 "$@"; }
remove="136 680"
# A click on the player's title bar, as long as a hand's: the desktop takes over while the button is down.
bar() { press 300 25; sleep 0.2; xdotool mouseup 1; sleep 0.2; }
# title: the pixels of the title line, as one number.
title() { import -silent -window "$window" -crop 396x42+300+54 -depth 8 rgb:- | sha256sum; }

start $music/songs; xdotool windowfocus --sync "$window"; waits list '4 songs'
# The eject key always shows the folders to play from. Only from there it goes back to the songs.
click $folder;                  waits list 'Play the 4 songs here'
click $folder;                  waits list '\|2 2 '
for other in m k ctrl+o alt+3; do
  key $other;                   waits list '^list \((What to do|Skins|Playlists|About this song)\)'
  click $folder;                waits list 'Play the 4 songs here'
  key Escape;                   waits list '\|2 2 '
done
click 51 680; waits popup Folder; click 51 592; waits list 'Add the 4 songs here'
click $folder;                  waits list 'Play the 4 songs here'
key Escape;                     waits list '\|2 2 '
# In the menu and the playlists, these keys move the choice, so that Up and Down go on from there.
# Of 20 playlists, 7 show, so a page is 6.
key ctrl+o End Up Return;       waits list '\(19 songs'
key ctrl+o Next Next Up Return; waits list '\(12 songs'
key ctrl+o End Prior Down Return; waits list '\(15 songs'
key ctrl+o End Home Down Return; waits list '\(2 songs'
key m End Return;               waits list '\(Click a song to select it\)' # The last one queues the selected songs.
key m End Home Down Return;     waits list '\(0 songs\)'

start $music/songs; xdotool windowfocus --sync "$window"; waits list '4 songs'
# A click on a title bar closes the popup, also if the desktop moves the window by it, and so does one in another window.
click $remove;                  waits popup Crop
bar;                            waits popup '^popup$'
key ctrl+shift+d; waits dock '^dock [0-9]'; sleep 0.5; list=$(in_sight '^Rattleamp playlist$')
xdotool mousemove --window "$list" 136 376 click 1; waits popup Crop
bar;                            waits popup '^popup$'
key j; finder; xdotool mousemove --window "$list" 136 376 click 1; waits popup Crop
finds 300 60;                   waits popup '^popup$'
finds $close_key;               waits finder '^finder$'
key ctrl+shift+d;               waits dock '^dock under open'

# What is being held goes before the volume, which shows a moment longer.
bar; key Down;                  waits headline '^headline Volume: 90%$'
press 540 151;                  waits headline '^headline Balance: 100% right$'
xdotool mouseup 1;              waits headline '^headline 1\. 1 \('
# What went wrong can be read to its end: it moves on.
key ctrl+j;                     waits list '\(Play a song first\)'
twice $(row 4);                 waits headline '^headline This is not an MP3 that can be played$'
sleep 0.3; before=$(title); sleep 0.5
[ "$(title)" != "$before" ] || fail "a long message stays still, so its end can't be read"
# About a song whose file is gone.
rm $music/songs/2.mp3; click $(row 2); key alt+3; waits list "\| The file is gone, or can't be opened \| File: 2.mp3"

# The same keys choose skins, which change the look at once.
key Escape k End;               waits look '^look Plain at '
key Home;                       waits look "^look Rattleamp's own look at "
key Escape

# After the last song the clock goes back to the beginning.
start "$music/songs/1.mp3"; xdotool windowfocus --sync "$window"; waits "" ' of 60$'
click 640 200;                  waits ended ' shows 0:00$'

[ $failed = 0 ] && echo "Panels: all tests passed."
exit $failed
