#!/bin/bash
# Folders of songs: their order, playing through them alone, damaged songs, and choosing a folder.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh
# Give PICTURE=file.png to see the window with the odd names in it.
PICTURE=${PICTURE:-}

good=build/tests/good/stereo.mp3
bad=build/tests/damaged/text.mp3
music=build/tests/music
rm -rf $music
mkdir -p "$music/Album 10" "$music/Album 2/Disc 1" $music/.hidden $music/nothing "$music/looks like.mp3"
for name in "Track 10" "track 2" "Track 1" "Track 03" "Zebra" "apple"; do cp $good "$music/$name.mp3"; done
cp $bad "$music/Track 4.MP3"
cp $good $music/.hidden.mp3
echo hello > $music/notes.txt
mkfifo $music/pipe.mp3
# Links are left out, wherever they lead.
ln -s /nowhere $music/lost.mp3
ln -s "$PWD/$good" $music/linked.mp3
ln -s / $music/top
ln -s . $music/itself
for n in 1 2 3; do cp $good "$music/Album 2/$n.mp3"; done
cp $good "$music/Album 2/Disc 1/deep.mp3"

# Nothing plays by itself. The order is the one that people expect, and only real songs are listed.
start $music
waits list '^list \(7 songs, 0:18\) \|1 apple 0:03\|2 Track 1 0:03\|3 track 2 0:03\|4 Track 03 0:03\|5 Track 4 -:--\|6 Track 10 0:03\|7 Zebra 0:03$'
waits "" '^0.0 Stopped '
# A click plays. Alone, it goes on through the folder, marks the damaged song, and ends.
twice $(row 3);   waits song '^song 3 of 7: track 2$'; waits "" Playing
ends || fail "the folder did not play to its end: $(tail -n 3 $said)"
[ "$(grep -a '^song' $said | cut -d ' ' -f 2 | xargs)" = "1 3 4 5 6 7" ] || fail "songs played: $(grep -a '^song' $said)"
grep -aq '|5 Track 4 Damaged|' $said || fail "the damaged song is not marked"

# A damaged song that was clicked says so and stays. (In a test, that ends the player.)
start $music
twice $(row 5)
ends && fail "a damaged song should end the test with an error"
[ "$(tail -n 1 $said)" = "This is not an MP3 that can be played" ] || fail "a clicked damaged song gave: $(tail -n 1 $said)"

# Next, and Previous across the damaged song. They stop at the ends.
start $music
click $next;      waits song '^song 2 '; waits "" Playing
click $previous;  waits song '^song 1 '
click $previous;  sleep 0.3; waits song '^song 1 '
twice $(row 6);   waits song '^song 6 '
click $previous;  waits song '^song 4 '
twice $(row 7);   waits song '^song 7 '
click $next;      sleep 0.3; waits song '^song 7 '

# Choosing a folder. The music goes on until a new folder is chosen.
start $music
twice $(row 1);   waits "" Playing
click $folder;    waits list '^list \(music\) \|> Play the 7 songs here [^|]*\|> Play everything, with the folders inside [^|]*\| Album 2 \| Album 10 \| looks like.mp3 \| nothing $'
waits "" Playing
click $(row 3);   waits list '^list \(Album 2\) \|> Up one folder \|> Play the 3 songs here [^|]*\|> Play everything, with the folders inside [^|]*\| Disc 1 $'
click $(row 4);   waits list '^list \(Disc 1\) \|> Up one folder \|> Play the 1 song here [^|]*$'
click $(row 1);   waits list '^list \(Album 2\)'
click $(row 1);   waits list '^list \(music\)'
click $(row 6);   waits list '^list \(nothing\) There is no music here.\|> Up one folder $'
click $folder;    waits list '^list \(7 songs'
click $folder;    waits list '^list \(nothing\)'
click $(row 1);   waits list '^list \(music\)'
click $(row 3);   waits list '^list \(Album 2\)'
click $(row 2);   waits list '^list \(3 songs, 0:09\) \|1 1 0:03\|2 2 0:03\|3 3 0:03$'; waits song '^song 1 of 3: 1$'; waits "" Playing

# An empty folder opens the browser. A folder or a file that isn't there says so, in the window.
start $music/nothing
waits list '^list \(nothing\) There is no music here.$'
start $music/Zebra.mp3
waits "" Playing

# Names that are odd, or not text at all, neither stop it nor draw over the rows around them.
mkdir $music/odd
accents=$(printf '\xcc\x81%.0s' $(seq 90))
cp $good "$music/odd/a$accents.mp3"
cp $good "$music/odd/"$'b\n\e[31m\xff\xfe.mp3'
cp $good "$music/odd/"$'c\xe2\x80\xae\xe2\x80\x8b.mp3'
cp $good "$music/odd/"$'\xe2\x80\x8b.mp3'
start $music/odd
waits list '^list \(4 songs, 0:12\)'
for n in 1 2 3 4; do twice $(row $n); waits song "^song $n of 4"; done
[ -z "$PICTURE" ] || import -window "$window" "$PICTURE"

# A folder that has gone says so, and the way out works.
mkdir $music/gone
start $music
click $folder;    waits list 'gone'
rmdir $music/gone
click $(row 5);   waits list "^list \\(\\) Can't open this folder\\|> Up one folder \$"
click $(row 1);   waits list '^list \(music\)'

# Broken speakers are not the songs' fault: nothing is skipped or marked.
SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=/nowhere/x start $music
click $next
ends && fail "broken speakers should end the test with an error"
last song | grep -q '^song 2 ' && ! grep -q Damaged $said || fail "with broken speakers: $(tail -n 3 $said)"

# A song that has taken the decoder over can't pretend that the computer is at fault, to stop the rest.
fake=build/tests/fake\ list
mkdir -p "$fake"
cp build/rattleamp build/*.ttf "$fake/"
printf '#!/bin/bash\n[ $1 = index ] || { printf "\\x44\\xac\\0\\0\\x02\\0\\0\\0\\x80\\x04\\0\\0\\0\\0\\0\\0"; exit 3; }\n' > "$fake/rattleamp-decoder"
chmod +x "$fake/rattleamp-decoder"
program="$fake/rattleamp" start $music
click $next
ends && fail "a fake decoder should end the test with an error"
last song | grep -q '^song 7 ' || fail "a fake decoder stopped the list: $(tail -n 3 $said)"

# 200 damaged songs in a row neither freeze it nor go round for ever.
mkdir build/tests/music/bad
for n in $(seq 200); do cp $bad $music/bad/$n.mp3; done
cp $good $music/bad/0.mp3
start $music/bad
twice $(row 1)
ends 600 && fail "the last song is damaged, so the test should end with an error"
[ "$(grep -ac '^song' $said)" = 201 ] || fail "$(grep -ac '^song' $said) of 201 songs were tried"
# The list follows the music.
grep -aq '|201 200 Damaged$' $said || fail "the list did not follow the music"

# 2000 songs: listed at once, and the wheel moves through them.
mkdir $music/many
for n in $(seq 2000); do ln $good $music/many/$n.mp3; done
begun=$(date +%s%N)
start $music/many
[ $((($(date +%s%N) - begun) / 1000000)) -lt 3000 ] || fail "2000 songs took too long to list"
waits list '\|1 1 .*\|7 7 '
xdotool mousemove --window "$window" 300 500 click 5;          waits list '^list [^|]*\|4 4 '
xdotool click 4 click 4;                                       waits list '^list [^|]*\|1 1 '
xdotool click --repeat 700 --delay 1 5;                        waits list '\|2000 2000 [^|]*$'
twice $(row 7);   waits song '^song 2000 of 2000: 2000$'

[ $failed = 0 ] && echo "Playlist: all tests passed."
exit $failed
