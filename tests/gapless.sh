#!/bin/bash
# One song follows another without a gap, and without anything lost or added.
set -uo pipefail
cd "$(dirname "$0")/.."
source tests/screen.sh

rm -rf build/tests/gapless
mkdir -p build/tests/gapless/{live,mixed,long}
music=build/tests/gapless
heard=$music/heard.raw
key() { xdotool key --delay 40 "$@"; }
python3 -I "tests/cut sound.py" cut $music || exit 1
for n in 1 2 3 4; do ffmpeg -v error -y -i $music/$n.wav -b:a 256k $music/live/$n.mp3 || exit 1; done
# A tag at the end must not cost the last bit of sound.
{ printf TAG; head -c 125 /dev/zero; } >> $music/live/2.mp3

# As the decoder gave it, not as loud as other songs.
as_it_is() { key e; waits even ' off$'; }

# record ORDER WHAT KEY...: plays the pieces from the start, and compares what the speakers got.
record() {
  local order=$1 what=$2
  shift 2
  SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=$heard start "$folder"
  xdotool windowfocus --sync "$window"
  waits list '4 songs, 0:0'
  as_it_is
  [ $# = 0 ] || key "$@"
  # The first one in the list, wherever we were.
  sleep 0.2; twice $(row 1);                       waits "" ' Playing '; waits "" ' Finished '
  [ -z "$player" ] || { kill $player; wait $player; } 2> /dev/null
  player=
  python3 -I "tests/cut sound.py" compare $music $heard "$order" || fail "$what"
}
folder=$music/live
record 1234 "four pieces in a row"
[ "$(grep -a '^song' $said | cut -d ' ' -f 2 | xargs)" = "1 2 3 4" ] || fail "these were shown: $(grep -a '^song' $said)"
grep -aq '^0 gaps' $said || fail "the speakers ran dry: $(grep -a gaps $said)"
grep -aE '^[0-9.]+ Playing at volume 100 of [0-9]+$' $said > /dev/null || fail "no length was shown"
# Whatever changes the order is followed, up to the last moment.
record 4321 "the order turned around" ctrl+r
queue() { for n in "$@"; do xdotool mousemove --window "$window" $(row $n) click 3; done; }
SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=$heard start $folder; xdotool windowfocus --sync "$window"
waits list '4 songs, 0:0'; as_it_is; key x; waits "" ' Playing '; sleep 1; queue 4 3; sleep 0.5; queue 3
waits song '^song 4 of 4'; key ctrl+v; waits "" ' (Finished|Stopped) '
kill $player 2> /dev/null; wait $player 2> /dev/null; player=
python3 -I "tests/cut sound.py" compare $music $heard 14 || fail "a song that was queued while the next one was ready"

# Taking the song that is on out of the list changes nothing of what is heard, whenever that is.
for wait in 0.5 2.5 2.8; do
  SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=$heard start $folder; xdotool windowfocus --sync "$window"
  waits list '4 songs, 0:0'; as_it_is; click $(row 1); key x; waits "" ' Playing '; sleep $wait; key Delete; waits "" ' Finished '
  kill $player 2> /dev/null; wait $player 2> /dev/null; player=
  python3 -I "tests/cut sound.py" compare $music $heard 1234 || fail "the song that is on was taken out after $wait seconds"
done

# The display changes when the next song is heard, not when its sound is queued.
start $folder; xdotool windowfocus --sync "$window"
waits list '4 songs, 0:0'; key x; waits song '^song 2 '; key c; waits "" '^0.[0-2] Paused at volume 100 of 2$'
# Things that happen while both are in the speakers' queue. Whatever they do, it goes on well.
for press in c v x z b Left Right "ctrl+j" "ctrl+r" s ctrl+v Delete ctrl+n; do
  for wait in 2.85 2.95; do
    start $folder; xdotool windowfocus --sync "$window"
    waits list '4 songs, 0:0'
    xdotool keydown ctrl; click $(row 1); xdotool keyup ctrl
    key x; waits "" ' Playing '; sleep $wait; key "$press"; sleep 0.3
    kill -0 $player 2> /dev/null || fail "$press after $wait seconds: the player ended: $(tail -n 2 $said)"
    grep -aq 'damaged\|odd\|slow' $said && fail "$press after $wait seconds: $(tail -n 2 $said)"
  done
done
# With nothing left to follow, or when told to stop, a song that is over doesn't start again, and the next
# one isn't played either. Song 1 is 2.95 seconds long, so when it is paused at 2.9, both are in the
# speakers' queue. How long it takes to get there depends on the computer, so this finds the right
# delay first. Then there is all the time to press KEY.
delay=280
in_the_last_moment() {
  for _ in $(seq 20); do
    start "$folder"; xdotool windowfocus --sync "$window"
    waits list ' songs, 0:0'; key x; waits "" ' Playing '; sleep ${delay:0:1}.${delay:1}; key c; waits "" ' Paused '
    case $(last) in
      2.9*) key "$1"; sleep 0.3; key c; waits "" ' Stopped '; return ;;
      2.*) delay=$((delay + 4)) ;; # Too early.
      *) delay=$((delay - 3)) ;; # Song 2 is on.
    esac
  done
  fail "$1: could not pause at 2.9 seconds: $(last)"
}
in_the_last_moment ctrl+v;      waits song '^song 2 '
mkdir $music/two; ln $music/live/[12].mp3 $music/two/
folder=$music/two
in_the_last_moment ctrl+r
folder=$music/live
# Stop goes to the beginning of the song that shows.
start $folder; xdotool windowfocus --sync "$window"
waits list '4 songs, 0:0'; key x; waits song '^song 2 '; key v; waits "" '^0.0 Stopped '; waits song '^song 2 '
# Stop after this song still stops, and one song on repeat joins with itself.
key ctrl+v x;                   waits song '^song 3 '; waits "" '^0.0 Stopped '
# With even volume, pieces of one album are all played alike. The first one decides. But after silence, a
# song gets its own.
start $folder; xdotool windowfocus --sync "$window"
waits list '4 songs, 0:0'; key x; waits song '^song 4 '; waits "" ' Finished '
[ "$(grep -ac '^even' $said)" = 1 ] || fail "the pieces were not played alike: $(grep -a '^even' $said | xargs)"
mkdir $music/faded $music/odd
for n in 1 2 3; do
  ffmpeg -v error -y -i $music/$n.wav -af "volume=0.$((n * 3)),apad=pad_dur=0.5" -b:a 256k $music/faded/$n.mp3 || exit 1
done
start $music/faded; xdotool windowfocus --sync "$window"
waits list '3 songs, 0:0'; key x; waits song '^song 3 '; waits "" ' Finished '
[ "$(grep -ac '^even' $said)" = 3 ] || fail "songs that fade out each need their own number: $(grep -a '^even' $said | xargs)"
# A song of only a few sound frames, and one that ends at the very lowest sample.
ffmpeg -v error -y -f lavfi -i "aevalsrc='0.5*sin(3000*t)':s=44100" -af atrim=end_sample=700 -b:a 256k $music/odd/1.mp3 || exit 1
ffmpeg -v error -y -f lavfi -i "aevalsrc='if(lt(t,1.5),0.5*sin(3000*t),-1)':s=44100:d=2" -af volume=3 -b:a 320k $music/odd/2.mp3 || exit 1
cp $music/live/3.mp3 $music/odd/3.mp3
start $music/odd; xdotool windowfocus --sync "$window"
waits list '3 songs, 0:0'; key x; waits song '^song 3 '; ends || fail "a tiny song and a full one: $(tail -n 2 $said)"
mkdir $music/one; ln $music/live/3.mp3 $music/one/3.mp3
SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=$heard start $music/one; xdotool windowfocus --sync "$window"
waits list '1 song, 0:0'; as_it_is; key r x; sleep 3; kill $player; wait $player 2> /dev/null; player=
python3 -I "tests/cut sound.py" compare $music $heard 3333 || fail "one short song on repeat"

# Another format can't join, but follows. So does a good song after a damaged one.
cp $music/live/1.mp3 $music/mixed/1.mp3; cp build/tests/good/48000.mp3 $music/mixed/2.mp3
head -c 3000 /dev/urandom > $music/mixed/3.mp3; cp $music/live/2.mp3 $music/mixed/4.mp3
cp "build/tests/good/mono 22050.mp3" $music/mixed/5.mp3
start $music/mixed; xdotool windowfocus --sync "$window"
waits list '|1 1 '; key x;      waits song '^song 5 of 5'
ends || fail "mixed formats: $(tail -n 3 $said)"
last list | grep -q '3 3 Damaged' || fail "the damaged one was not marked: $(last list)"

# A decoder that has been taken over sends impossible amounts of silence, or none of the next song.
fake=$(mktemp -d)
trap 'kill $player $screen 2> /dev/null; rm -rf "$fake"' EXIT
cp build/*.ttf build/plain.wsz build/rattleamp "$fake/"
real=$PWD/build/rattleamp-decoder
for trim in '\xff\xff\xff\xff' '\xff\xff\xff\x80' '\x00\xf0\xff\x80' '\xff\x0f\x00\x80'; do
  printf '#!/bin/bash\n"%s" $1 | { [ $1 = sound -o $1 = index ] || exec cat; head -c 12; head -c 4 > /dev/null; printf "%s"; exec cat; }\n' "$real" "$trim" > "$fake/new"
  chmod +x "$fake/new"; mv "$fake/new" "$fake/rattleamp-decoder"
  program="$fake/rattleamp" start $folder; xdotool windowfocus --sync "$window"
  waits list '4 4 '; key x; ends 200 || fail "a trim of $trim: $(tail -n 2 $said)"
done
printf '#!/bin/bash\n[ $1 = sound ] || exec "%s" $1\n[ -e "%s" ] && exec sleep 60\n: > "%s"; exec "%s" sound\n' "$real" "$fake/first" "$fake/first" "$real" > "$fake/new"
chmod +x "$fake/new"; mv "$fake/new" "$fake/rattleamp-decoder"
program="$fake/rattleamp" start $folder; xdotool windowfocus --sync "$window"
waits list '4 4 '; key x;       waits song '^song 2 '; waits list '2 2 Damaged'

# One says that the song is one sound frame shorter than what the speakers' queue holds, and then never
# stops sending. That must not keep the player busy forever.
cat > "$fake/new" <<'FAKE'
#!/bin/bash
header='\x44\xac\0\0\2\0\0\0\x80\4\0\0\0\0\0\0'
case $1 in
  index) printf "$header"'\0\0\0\0\0\0\0\0\x5f\x22\0\0\0\0\0\0' ;;
  sound) printf "$header"; sleep 1; exec cat /dev/zero ;;
  *) exit 1 ;;
esac
FAKE
chmod +x "$fake/new"; mv "$fake/new" "$fake/rattleamp-decoder"
program="$fake/rattleamp" start $folder; xdotool windowfocus --sync "$window"
waits list '4 4 '; key x;       waits song '^song 4 of 4'; ends

[ $failed = 0 ] && echo "Gapless: all tests passed."
exit $failed
