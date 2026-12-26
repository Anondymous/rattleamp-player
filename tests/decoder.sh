#!/bin/bash
# Checks the decoder alone. It may refuse a file, but nothing may crash it.
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0
fail() { echo "FAILED: $*" >&2; failed=1; }

# The same decoder, with checks that stop it at any memory error or undefined behavior.
# It can't lock itself down, since the checks need more than that allows.
checked=build/tests/checked-decoder
gcc -std=gnu11 -g -O1 -fwrapv -fsanitize=address,undefined -fno-sanitize-recover=all \
  -DFUZZ -DREPLAY tests/fuzz.c -o "$checked" -lm || exit 1

# header FILE: prints the rate and the channels that the decoder's output starts with.
header() { od -An -tu4 -N8 "$1" | xargs; }

# good FILE RATE CHANNELS: three seconds of sound, give or take the encoder's padding.
good() {
  local out=build/tests/out seconds
  build/rattleamp-decoder sound < "build/tests/good/$1" > "$out" || fail "$1: exit code $?"
  [ "$(header "$out")" = "$2 $3" ] || fail "$1: wrong format: $(header "$out")"
  seconds=$(awk -v b="$(stat -c %s "$out")" -v r="$2" -v c="$3" 'BEGIN { print (b - 16) / (r * c * 2) }')
  awk -v s="$seconds" 'BEGIN { exit !(s > 2.9 && s < 3.3) }' || fail "$1: $seconds seconds of sound"
}
good stereo.mp3 44100 2
good variable.mp3 44100 2
good 48000.mp3 48000 2
good "mono 22050.mp3" 22050 1
good "mono 8000.mp3" 8000 1
good layer2.mp3 44100 2
good "big tag.mp3" 44100 2

# The index's last number is the song's length: 116 MP3 frames of 1152 samples. The frame
# before them, which only holds facts, doesn't count.
length=$(build/rattleamp-decoder index < build/tests/good/stereo.mp3 | tail -c 8 | od -An -tu8 | xargs)
[ "$length" = $((116 * 1152)) ] || fail "the index says that stereo.mp3 is $length samples long"

# A tag at the end changes nothing.
for tag in TAG APETAGEX; do
  { cat build/tests/good/stereo.mp3; printf $tag; head -c 200 /dev/zero; } > build/tests/tagged.mp3
  for job in sound index loudness; do
    cmp -s <(build/rattleamp-decoder $job < build/tests/good/stereo.mp3) <(build/rattleamp-decoder $job < build/tests/tagged.mp3) || fail "$job: $tag at the end"
  done
done

# loudness FILE: hundredths of a LUFS, the highest sample, and whether that is all of the song.
loudness() { build/rattleamp-decoder loudness < "$1" | od -An -td4 | xargs; }
# FFmpeg measures the same sound. For one channel it gives 3.01 less, as it thinks of one speaker.
for name in stereo variable 48000 "mono 22050" "mono 8000" layer2; do
  build/rattleamp-decoder sound < "build/tests/good/$name.mp3" > build/tests/out
  read -r rate channels < <(header build/tests/out)
  tail -c +17 build/tests/out > build/tests/plain.raw
  expected=$(ffmpeg -nostats -f s16le -ar $rate -ac $channels -i build/tests/plain.raw -af ebur128 -f null - 2>&1 | awk '$1 == "I:" { print $2 }' | tail -n 1)
  highest=$(python3 -Ic 'import array, sys; print(max(map(abs, array.array("h", open(sys.argv[1], "rb").read()))))' build/tests/plain.raw)
  read -r level peak whole <<< "$(loudness "build/tests/good/$name.mp3")"
  awk -v l="$level" -v e="$expected" -v c="$channels" 'BEGIN { d = l / 100 - e - (c == 1 ? 3.01 : 0); exit !(e < -5 && d > -0.2 && d < 0.2) }' || fail "$name: loudness $level, but FFmpeg says $expected"
  [ "$peak $whole" = "$highest 1" ] || fail "$name: the highest sample is $highest, not $peak ($whole)"
done
ffmpeg -v error -y -f lavfi -i "anullsrc=r=44100:cl=stereo:d=3" -b:a 64k build/tests/silent.mp3
[ "$(loudness build/tests/silent.mp3)" = "-7000 0 1" ] || fail "silence: $(loudness build/tests/silent.mp3)"
# Only the first ten minutes are measured. Silence after a sound must not take longer than sound does: the
# filters' memories fade to numbers that processors are very slow with.
ffmpeg -v error -y -f lavfi -i "aevalsrc='0.3*sin(2764*t)*lt(t,2)':s=44100:d=660" -ac 2 -b:a 64k build/tests/hidden.mp3
begun=$(date +%s%N)
level=$(loudness build/tests/hidden.mp3)
took=$((($(date +%s%N) - begun) / 1000000))
[ "${level##* }" = 0 ] && [ "${level%% *}" -gt -2000 ] || fail "eleven minutes: $level"
[ $took -lt 3000 ] || fail "measuring a song with a long silence took $took milliseconds"

for file in build/tests/damaged/*.mp3 build/tests/good/*.mp3 tests/damaged/*; do
  [ -f "$file" ] || continue
  for job in sound index tags loudness; do
    timeout 10 build/rattleamp-decoder $job < "$file" > /dev/null
    code=$?
    [ $code -le 2 ] || fail "$file: exit code $code for $job"
  done
  timeout 60 "$checked" "$file" || fail "$file: the checked decoder stopped"
done
for file in empty "one byte" random "random and long" text wav "only a tag"; do
  build/rattleamp-decoder sound < "build/tests/damaged/$file.mp3" > /dev/null
  code=$?
  [ $code = 1 ] || fail "$file should have no sound, but the exit code is $code"
done

# What the encoder says that it added before and after the song: 40000 samples become 36 frames.
ffmpeg -v error -y -f lavfi -i "sine=440:r=44100,atrim=end_sample=40000" -b:a 128k build/tests/exact.mp3
for job in sound index; do
  read -r rate channels length trim <<< "$(build/rattleamp-decoder $job < build/tests/exact.mp3 | od -An -tu4 -N16)"
  total=$((36 * length)) before=$((trim >> 12 & 4095)) after=$((trim & 4095))
  [ "$rate $channels $length $((trim >> 31)) $((total - before - after))" = "44100 1 1152 1 40000" ] || fail "exact.mp3: $rate $channels $length $trim for $job"
done
# Without that frame there is nothing to say, and no sound is lost.
[ "$(build/rattleamp-decoder index < build/tests/long/minute.mp3 | od -An -tu4 -j12 -N4 | xargs)" = 0 ] || fail "minute.mp3 has a trim"

# Sound and index agree on how long a song is, from the start and from every noted place in it. After
# a jump, only the last places may give nothing, and src/decoder.rt doesn't jump to those.
python3 - build/tests/ends/*.mp3 build/tests/good/variable.mp3 << 'E' || fail "the sound and the index disagree"
import struct, subprocess, sys
def run(job, song, at=0):
    song.seek(at)
    done = subprocess.run(["build/rattleamp-decoder", job], stdin=song, stdout=subprocess.PIPE)
    return done.returncode, done.stdout
bad = 0
for name in sys.argv[1:]:
    song = open(name, "rb", buffering=0)
    out = run("index", song)[1]
    length = struct.unpack("<4I", out[:16])[2]
    *places, total = struct.unpack(f"<{len(out) // 8 - 2}Q", out[16:])
    for i, place in enumerate(places):
        left = total - i * 32 * length
        code, sound = run("sound", song, place)
        channels = struct.unpack("<II", sound[:8])[1] if sound else 1
        got = (len(sound) - 16) // 2 // channels
        if left >= 12 * length and (code != 0 or abs(got - left) > length):
            print(f"{name}: from place {i} of {len(places)}: {got} samples, not {left}, exit code {code}")
            bad = 1
sys.exit(bad)
E

# While it waits for someone to read its sound, look at what it can still do.
mkfifo build/tests/stuck
build/rattleamp-decoder sound < "build/tests/long/10 hours.mp3" > build/tests/stuck 7< /etc/passwd &
decoder=$!
exec 8< build/tests/stuck
head -c 100 <&8 > /dev/null
sleep 0.3
grep -q '^Seccomp:[[:space:]]*1$' /proc/$decoder/status || fail "the decoder is not locked down"
open=$(ls /proc/$decoder/fd | xargs)
[ "$open" = "0 1" ] || fail "the decoder still has these open: $open"
exec 8<&-
wait $decoder
code=$?
[ $code = 2 ] || [ $code = 141 ] || fail "the decoder should end when no one listens, but the exit code is $code"
rm build/tests/stuck

[ $failed = 0 ] && echo "Decoder: all tests passed."
exit $failed
