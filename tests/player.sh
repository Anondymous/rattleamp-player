#!/bin/bash
# Checks the whole player, with SDL's stand-ins for a screen and speakers. The stand-in speakers
# take sound at the speed that real ones would.
set -uo pipefail
cd "$(dirname "$0")/.."
export SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy RATTLEAMP_TEST=1
failed=0
fail() { echo "FAILED: $*" >&2; failed=1; }

for file in build/tests/good/*.mp3; do
  said=$(timeout 10 build/rattleamp "$file" 2>&1) || fail "$file: exit code $?: $said"
  grep -qx '3\.[0-9] Finished at volume 100 of 3' <<< "$said" && grep -qx '0 gaps' <<< "$said" || fail "$file: $said"
done

# Exactly the decoder's sound reaches the speakers, times the one number that makes this song as loud as
# others: nothing lost, repeated or changed. SDL can write what it would play to a file.
for name in stereo "mono 22050"; do
  SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=build/tests/heard build/rattleamp "build/tests/good/$name.mp3" > build/tests/said 2>&1
  build/rattleamp-decoder sound < "build/tests/good/$name.mp3" > build/tests/decoded
  gain=$(sed -n 's/^even //p' build/tests/said)
  python3 -I tests/heard.py build/tests/decoded build/tests/heard "$gain" "$gain" || fail "$name: the speakers did not get exactly the decoded sound"
done

# refuses FILE MESSAGE
refuses() {
  local said code
  said=$(timeout 10 build/rattleamp "$1" 2>&1)
  code=$?
  [ $code = 1 ] && [ "$(tail -n 1 <<< "$said")" = "$2" ] || fail "$1: exit code $code: $said"
}
damaged=build/tests/damaged
for file in empty "one byte" random "random and long" text wav "only a tag"; do
  refuses "$damaged/$file.mp3" "This is not an MP3 that can be played"
done
refuses "$damaged/pipe.mp3" "This is not a file"
refuses "$damaged/nowhere.mp3" "There is no such file or folder"

# These have some good sound in them, so they play.
for file in "cut off" overwritten "two rates" "stereo and mono" "huge tag"; do
  said=$(timeout 15 build/rattleamp "$damaged/$file.mp3" 2>&1) || fail "$file: exit code $?: $said"
done

# Ten hours: little memory, and no decoder left behind when the player is killed.
build/rattleamp "build/tests/long/10 hours.mp3" > /dev/null 2>&1 &
player=$!
sleep 3
kilobytes=$(awk '/VmRSS/ { print $2 }' /proc/$player/status)
[ "${kilobytes:-999999}" -lt 80000 ] || fail "10 hours: $kilobytes KB of memory"
decoder=$(pgrep -P $player)
[ -n "$decoder" ] || fail "10 hours: no decoder is running"
kill -9 $player
wait $player 2> /dev/null
sleep 1
# A process that has ended can stay listed as a zombie (Z) until something collects it.
state=$(awk '/^State:/ { print $2 }' "/proc/$decoder/status" 2> /dev/null)
[ -z "$state" ] || [ "$state" = Z ] || fail "a decoder was left running ($state)"

# A decoder that a hostile song has taken over can send anything. Try some fakes in its place.
fake=build/tests/fake
mkdir -p $fake
cp build/rattleamp build/*.ttf $fake/
# fakes MESSAGE SCRIPT
fakes() {
  local said
  printf '#!/bin/bash\n%s\n' "$2" > $fake/rattleamp-decoder
  chmod +x $fake/rattleamp-decoder
  said=$(timeout 20 $fake/rattleamp build/tests/good/stereo.mp3 2>&1)
  [ "$(tail -n 1 <<< "$said")" = "$1" ] || fail "a fake decoder ($2) gave: $said"
  ! pgrep -f "$PWD/$fake/rattleamp-decoder" > /dev/null || fail "a fake decoder ($2) was left running"
}
good='\x44\xac\0\0\x02\0\0\0\x80\x04\0\0\0\0\0\0'
odd="The decoder sent something odd"
slow="The decoder is too slow or has stopped"
fakes "$odd" "printf '\\x45${good#????}'"
fakes "$odd" "printf '\\x44\\xac\\0\\0\\xff\\xff\\xff\\xff'; exec cat /dev/zero"
fakes "$odd" "printf '\\x44\\xac'"
fakes "$odd" "exit 0"
fakes "$slow" "exec sleep 60"
fakes "$slow" "printf '$good'; while printf xxxx; do sleep 0.5; done"
fakes "This file is damaged and stopped the decoder" "printf '$good'; kill -SEGV \$\$"
# An index that never ends must not fill up memory or stop the song.
fakes "0 gaps" "[ \$1 = sound ] || { printf '$good'; exec cat /dev/urandom; }; exec $PWD/build/rattleamp-decoder sound"
# An index that sends something odd is ended at once. Here the sound waits for that.
rm -f $fake/pid
fakes "0 gaps" "[ \$1 = sound ] || { echo \$\$ > $fake/pid; printf 1234567812345678; exec sleep 60; }
until [ -s $fake/pid ] && ! kill -0 \$(< $fake/pid); do sleep 0.1; done 2> /dev/null; exec $PWD/build/rattleamp-decoder sound"

[ $failed = 0 ] && echo "Player: all tests passed."
exit $failed
