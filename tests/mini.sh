#!/bin/bash
# Mini mode, in our own look and with a skin.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh
command -v import > /dev/null || { echo "The tests need import. See README.md." >&2; exit 1; }

rm -rf build/tests/mini
mkdir -p build/tests/mini/{songs,home/skins}
music=build/tests/mini
export HOME=$PWD/$music/home
cp build/tests/skins/flat.wsz "$HOME/skins/"
for n in $(seq 20); do ln build/tests/long/minute.mp3 $music/songs/$n.mp3; done
key() { xdotool key --delay 40 "$@"; }
color() { import -silent -window "$window" -crop "1x1+$1+$2" -depth 8 rgb:- 2> /dev/null | od -An -tu1 | xargs; }
of() { grep "^$1 " build/tests/skins/colors.txt | cut -d ' ' -f 2-; }
# shows X Y PART [COLOR]: until this part of the skin is there, in the skin's own pixels.
shows() {
  local want=${4:-$(of $3)}
  for _ in $(seq 60); do [ "$(color $(spot $1 $2))" = "$want" ] && return; sleep 0.05; done
  fail "$3 at $1, $2: the color is $(color $(spot $1 $2)), not $want"
}
spot() { echo $(($1 * 3 + 1)) $(($2 * 3 + 1)); }
# The player as a bar, with the list under it and without it, and the same for the whole player.
bar_and_list() { waits look ' at 724x478$'; }
small() { waits look ' at 724x64$'; }
whole() { waits look ' at 724x718$'; }
alone() { waits look ' at 724x304$'; }

start $music/songs; xdotool windowfocus --sync "$window"
waits list '20 songs, 20:'
click $shrink;                  small
[ "$(xdotool getwindowgeometry "$window" | tail -n 1 | xargs)" = "Geometry: 724x64" ] || fail "the window did not shrink"
click 371 32;                   bar_and_list
twice 300 164;                  waits song '^song 2 of 20'; key v; waits "" ' Stopped '; twice 300 126; waits song '^song 1 '; key v Escape
click 371 32;                   small
click 484 32;                   waits "" ' Playing '
click 580 32;                   waits song '^song 2 '
click 436 32;                   waits song '^song 1 '
click 484 32;                   waits "" ' Paused '
click 60 32;                    waits "" ' Paused .* left$'
click 60 32;                    waits "" ' of 60$'
click 532 32;                   waits "" ' Stopped '
click 240 32; key shift+Left; waits balance ' -10$'; key shift+Right e; waits even ' off$'; key e
key b x Up Down Down;           waits "" ' Playing at volume 80 '; small
# Where the list would be, there is nothing, and turning the wheel does no harm.
xdotool mousemove --window "$window" 300 32 click 4 click 5 click 5 click 3; key s s ctrl+r ctrl+r alt+Down Delete
kill -0 $player || fail "the player ended in mini mode"
click 670 32;                   whole; waits list '\|1 1 .*\|7 7 '
# Whatever needs the list brings it back, and hiding it ends that.
key ctrl+w;                     small; key alt+e; bar_and_list
for one in "ctrl+j Find" "ctrl+s Find" "k Skins" "m What.to.do" "ctrl+o Playlists" "alt+3 About.this.song"; do
  read -r press what <<< "$one"
  key alt+e; small
  key $press;                   bar_and_list; waits list "$what"
  case $what in Find) key Escape ;; esac
done
key alt+e;                      small; waits list '^list \(20 songs'
key j; finder; small; key Escape
key alt+e;                      bar_and_list; key alt+e; small
# It stays small when another song comes.
key b;                          waits song '^song 3 '; small
key ctrl+w;                     whole
# From the menu.
key m; for _ in $(seq 20); do key Down; done; key Return; small
key ctrl+w;                     whole
# The list goes away with the player, and comes back as it was, whatever was done with it meanwhile.
key alt+e;                      alone; key ctrl+w; small; key alt+e; bar_and_list; key ctrl+w; alone; key alt+e; whole
# As a bar, under the whole player and under the small one.
key ctrl+shift+w;               waits look ' at 724x350$'; waits dock ' bar$'
key ctrl+w;                     small; key ctrl+shift+w; waits look ' at 724x110$'
click 697 89;                   small; waits dock ' closed$'
key ctrl+shift+w;               waits look ' at 724x110$'
click 663 89;                   bar_and_list
key ctrl+w;                     waits look ' at 724x350$'; key ctrl+shift+w; whole
# The place in a long list stays, whatever happens to the list. Only another song moves it.
xdotool mousemove --window "$window" 300 500 click 5 click 5; waits list '\|7 7 .*\|13 13 '
key ctrl+shift+w ctrl+shift+w;  waits dock ' open$'; waits list '\|7 7 .*\|13 13 '
key alt+e alt+e ctrl+w ctrl+w;  whole; waits list '\|7 7 .*\|13 13 '
key ctrl+shift+w v; key Left; click $previous; waits song '^song 2 '; key ctrl+shift+w; waits list '\|2 2 .*\|8 8 '

# With a skin. Winamp calls it "windowshade", and skins have the pictures for it.
key k Down Down;                waits look '^look flat at 825x1044$'
shows 255 4 shade
click $(spot 258 7);            waits look '^look flat at 825x42$'
key alt+e;                      waits look '^look flat at 825x738$'
shows 5 15 list_top_left;       shows 5 200 list_left
key alt+e;                      waits look '^look flat at 825x42$'
shows 20 5 mini_bar;            shows 7 4 menu; shows 245 4 minimize; shows 265 4 close; shows 255 4 whole
key v;                          waits "" ' Stopped '; shows 227 5 mini_track; shows 230 5 mini_track
click $(spot 181 7);            waits "" ' Playing '; key c; waits "" ' Paused '
shows 227 5 mini_knob_left
click $(spot 235 7);            waits "" '^3[0-9].[0-9] Paused'
shows 235 7 mini_knob_middle;   shows 227 5 mini_track
click $(spot 242 7);            waits "" '^(59|60).[0-9] Paused'; shows 241 7 mini_knob_right
click $(spot 130 7);            waits "" ' left$'; shows 129 5 letter_1_15
click $(spot 130 7);            waits "" ' of 60$'; shows 129 5 letter_0_30; shows 135 5 letter_1_0
click $(spot 235 7);            waits "" '^3[0-9].[0-9] Paused'
key x;                          waits "" ' Playing '
click $(spot 190 7);            waits "" ' Paused '
click $(spot 199 7);            waits "" ' Stopped '
now=$(last song | cut -d ' ' -f 2)
click $(spot 208 7);            waits song "^song $((now + 1)) "
click $(spot 172 7);            waits song "^song $now "
click $(spot 219 7);            waits look '^look flat at 825x738$'; waits list 'Play the 20 songs'
key alt+e;                      waits look ' at 825x42$'
key ctrl+d;                     waits look ' at 1100x56$'
key ctrl+d ctrl+d;              waits look ' at 825x42$'
click $(spot 10 7);             waits look ' at 825x738$'; waits list 'Skins'
key Up Up;                      bar_and_list
click 702 32
ends || fail "the close key gave an error"

[ $failed = 0 ] && echo "Mini: all tests passed."
exit $failed
