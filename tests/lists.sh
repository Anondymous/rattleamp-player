#!/bin/bash
# Saving and opening playlists, also hostile ones, and song info.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh

rm -rf build/tests/lists
mkdir -p build/tests/lists/{songs/in,home,other,"other home/playlists"}
good=$PWD/build/tests/good/stereo.mp3
minute=$PWD/build/tests/long/minute.mp3
music=$PWD/build/tests/lists
export HOME=$music/home
lists=$HOME/playlists
key() { xdotool key --delay 40 "$@"; }
open() { start "$1"; xdotool windowfocus --sync "$window"; }
say() { waits list "$1"; xdotool type --delay 0 "$2"; }

ln "$good" "$music/songs/1 one.mp3"; ln "$good" "$music/songs/2 två.mp3"; ln "$good" "$music/songs/3 & \"three\" #.mp3"
ln "$minute" "$music/songs/in/four.mp3"
ln "$good" "$music/songs/5 with a"$'\n'"break.mp3"; ln "$good" "$music/songs/6 ends here .mp3"

# Saving: whole paths, and what can't be read back is left out.
open "$music/songs"
waits list '5 songs, 0:15'
key ctrl+s;                     say '\|Find ' "My songs"; key Return
waits list '^list \(Saved, without 1 song\)'
want="#EXTM3U
#EXTINF:3,1 one
$music/songs/1 one.mp3
#EXTINF:3,2 två
$music/songs/2 två.mp3
#EXTINF:3,3 & \"three\" #
$music/songs/3 & \"three\" #.mp3
#EXTINF:3,6 ends here 
$music/songs/6 ends here .mp3"
[ "$(cat "$lists/My songs.m3u8")" = "$want" ] || fail "the playlist says: $(cat "$lists/My songs.m3u8")"
[ "$(ls -A "$lists")" = "My songs.m3u8" ] || fail "something was left beside it: $(ls -A "$lists")"

# Opening it plays it. The end of the row adds it instead.
key ctrl+n ctrl+o;              waits list '^list \(Playlists\) \| My songs $'
key Return;                     waits "" ' Playing '; waits list '^list \(4 songs.*\|2 2 två .*\|4 6 ends here '
key v ctrl+o;                   waits list '\| My songs \+ Add$'
click $(plus 1);                  waits list '^list \(Added 4 songs\)'
key Escape;                     waits list '^list \(8 songs'; waits "" ' Stopped '

# Replacing one asks for a second Enter. Any change to the name takes that back.
cp "$lists/My songs.m3u8" "$music/before"
key ctrl+s;                     say '\|Find ' "My songs"; key Return
waits list '^list \(Enter replaces the old one\)'
key x BackSpace Return;         waits list '^list \(Enter replaces the old one\)'
: > "$lists/My songsx.m3u8"
key x Return;                   waits list '^list \(Enter replaces the old one\) \|Find My songsx'
xdotool keydown Return; sleep 0.1; xdotool keyup Return; waits list '^list \(Saved\)'
# Holding Enter down asks all the same.
key ctrl+s;                     say '\|Find ' "My songs"; xdotool keydown Return; sleep 1.2; xdotool keyup Return
waits list '^list \(Enter replaces the old one\) \|Find My songs'
cmp -s "$lists/My songs.m3u8" "$music/before" || fail "it was replaced too early"
key Return;                     waits list '^list \(Saved\)'
[ "$(grep -c mp3 "$lists/My songs.m3u8")" = 8 ] || fail "it was not replaced"
# Names that could lead elsewhere, or that something else has.
key ctrl+s;                     say '\|Find ' "../out/side"; waits list 'Find ..outside\|'
key Return;                     waits list '^list \(That can.t be a name\)'
key ctrl+BackSpace Return;      waits list '^list \(That can.t be a name\)'
echo precious > "$music/precious"
ln -s "$music/precious" "$lists/link.m3u8"; ln -s "$music/precious" "$lists/way.m3u8.new"; mkdir "$lists/folder.m3u8"
xdotool type --delay 0 "link"; key Return; waits list '^list \(Something else has that name\)'
key Return Return;              waits list '^list \(Something else has that name\)'
key ctrl+BackSpace; xdotool type --delay 0 "folder"; key Return; waits list '^list \(Something else has that name\)'
key ctrl+BackSpace; xdotool type --delay 0 "way"; key Return; waits list '^list \(Saved\)'
[ "$(cat "$music/precious")" = precious ] || fail "a link was followed when saving"
[ -f "$lists/way.m3u8" ] && [ ! -L "$lists/way.m3u8" ] || fail "way.m3u8 is not a file of its own"
key ctrl+n ctrl+s;              waits list '^list \(There are no songs to save\)'

# Playlists from elsewhere: of Windows, in an old encoding, with everything that is not a song.
export HOME="$music/other home"
lists=$HOME/playlists
ln -s "$music/songs" "$lists/songs"
mkfifo "$music/other/pipe.mp3"
printf '\xef\xbb\xbf#EXTM3U\r\n#EXTINF:1,x\r\nsongs\\1 one.mp3\r\n\r\nsongs/in/four.MP3\r\nsongs/in/four.mp3\r\nC:\\Music\\gone.mp3\r\nhttp://example.com/a.mp3\r\nsongs/../songs/2 två.mp3\r\n%s\r\n/etc/passwd\r\n../../other/pipe.mp3\r\n/dev/zero\r\n' "$music/songs/1 one.mp3" > "$lists/a windows.m3u"
printf 'songs/2 tv\xe5.mp3\nsongs/1 one.mp3' > "$lists/b old.m3u"
{ head -c 100000 /dev/zero; echo; head -c 900000 /dev/zero | tr '\0' a; echo .mp3; echo "songs/1 one.mp3"; } > "$lists/c odd.m3u"
head -c 9000000 /dev/zero | tr '\0' '\n' > "$lists/d large.m3u"
: > "$lists/e empty.m3u"
echo "nothing.mp3" > "$lists/f gone.m3u"
ln -s /dev/zero "$lists/g link.m3u"
head -c 300000 /dev/urandom > "$lists/h noise.m3u"
open "$music/songs"
key ctrl+o;                     waits list '^list \(Playlists\) \| a windows \+ Add\| b old .*\| c odd .*\| d large .*\| e empty .*\| f gone .*\| h noise \+ Add$'
pick() { key ctrl+o; waits list '\(Playlists\)'; click $(row $1); }
click $(row 1);                 waits list '^list \(4 of 7 songs are here\) \|1 1 one .*\|2 four .*\|3 2 två .*\|4 1 one '
pick 2;                         waits list '^list \(2 songs, .*\|1 2 två .*\|2 1 one '
pick 3;                         waits list '^list \([^|]*\) \|1 1 one [^|]*$'
pick 4;                         waits list '^list \(This playlist is too large\)'; key Escape
pick 5;                         waits list '^list \(It has no songs\)'; key Escape
pick 6;                         waits list '^list \(None of its songs are here\)'; key Escape
pick 7;                         sleep 0.3; kill -0 $player || fail "noise ended the player"
# As many as fit in the list, and what is saved can be opened again.
long=$music/other/$(printf 'a long name %.0s' $(seq 15))
mkdir "$long"; ln "$good" "$long/song.mp3"
for _ in $(seq 20100); do echo "$long/song.mp3"; done > "$lists/a many.m3u"
key Escape; key ctrl+o Return;  waits list '^list \(First 20000 songs'
key ctrl+o;                     waits list Playlists; click $(plus 1); waits list '^list \(Added 0 songs\)'
key ctrl+s;                     say '\|Find ' "0"; key Return; waits list '^list \(Saved\)'
key ctrl+n ctrl+o Return;       waits list '^list \(20000 songs'
# One given at the start plays too.
open "$lists/a windows.m3u";    waits "" ' Playing '; waits song '^song 1 of 4: 1 one$'; waits list '^list \(4 of 7 songs are here\)'

# Song info: of the only selected song, or else of the one that is on.
ffmpeg -v error -y -i "$good" -c copy -map_metadata -1 -metadata artist="Some Band" -metadata title="Some Title" -metadata album="Some Album" -metadata date=1987 "$music/other/a.mp3"
{ cat "build/tests/good/mono 22050.mp3"; printf 'TAG%-30s%-30s%-30s1999' Old Band Album | tr ' ' '\0'; head -c 31 /dev/zero; } > "$music/other/b.mp3"
head -c 5000 /dev/urandom > "$music/other/c.mp3"
open "$music/other"
waits list '\|1 Some Band - Some Title 0:03\|2 Band - Old 0:03'
key alt+3
waits list '^list \(About this song\) \| Title: Some Title \| Artist: Some Band \| Album: Some Album \| Year: 1987 \| Format: MP3, 1[0-9]+ kbps, 44100 Hz, stereo, 0.[01] MB \| File: a.mp3 \| Folder: .*/other $'; key Next; waits list 'Sound: through Linux'; key Prior
key Return;                     waits list '^list \(3 songs'
xdotool keydown ctrl; click $(row 2); xdotool keyup ctrl
key alt+3;                      waits list '\| Title: Old \| Artist: Band \| Album: Album \| Year: 1999 \| Format: MP3, 4[0-9] kbps, 22050 Hz, mono, '
key Escape Delete;              waits list '^list \(Removed 1 song\)'
xdotool keydown ctrl; click $(row 2); xdotool keyup ctrl
key alt+3;                      waits list '\| Title: - \| Artist: - \| Album: - \| Year: - \| Format: MP3, 0.0 MB \| File: c.mp3 '
key Escape ctrl+n alt+3;        sleep 0.2; waits list '^list \(0 songs\)'

[ $failed = 0 ] && echo "Lists: all tests passed."
exit $failed
