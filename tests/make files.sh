#!/bin/bash
# Makes the MP3s that the tests use, from plain tones. No real music is kept in this repo.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v ffmpeg > /dev/null || { echo "The tests need ffmpeg." >&2; exit 1; }
files=build/tests
rm -rf "$files"
mkdir -p "$files"/{good,damaged,long}

# tone SECONDS RATE CHANNELS FILE OPTION...
tone() {
  ffmpeg -v error -y -f lavfi -i "sine=frequency=440:sample_rate=$2:duration=$1" -ac "$3" "${@:5}" "$files/$4"
}

tone 3 44100 2 good/stereo.mp3 -b:a 128k
tone 3 44100 2 good/variable.mp3 -q:a 4
tone 3 48000 2 good/48000.mp3 -b:a 320k
tone 3 22050 1 "good/mono 22050.mp3" -b:a 48k
tone 3 8000 1 "good/mono 8000.mp3" -b:a 16k
tone 3 44100 2 good/layer2.mp3 -c:a mp2 -f mp2
cp "$files/good/stereo.mp3" "$files/good/名前 & \"quotes\" %s.mp3"

# id3 SIZE: the 10 bytes that start a tag which claims to hold SIZE bytes.
id3() {
  printf 'ID3\x03\x00\x00'
  printf "\\x$(printf %02x $(($1 >> 21 & 127)))\\x$(printf %02x $(($1 >> 14 & 127)))"
  printf "\\x$(printf %02x $(($1 >> 7 & 127)))\\x$(printf %02x $(($1 & 127)))"
}
big=$((20 * 1024 * 1024))
{ id3 $big; head -c $big /dev/zero; cat "$files/good/stereo.mp3"; } > "$files/good/big tag.mp3"

cd "$files"
: > damaged/empty.mp3
printf 'x' > "damaged/one byte.mp3"
openssl enc -aes-128-ctr -K 00 -iv 00 -in /dev/zero 2> /dev/null | head -c 5000 > damaged/random.mp3 || true
openssl enc -aes-128-ctr -K 01 -iv 00 -in /dev/zero 2> /dev/null | head -c 6000000 > "damaged/random and long.mp3" || true
yes 'This is not music.' | head -c 20000 > damaged/text.mp3 || true
ffmpeg -v error -y -i good/stereo.mp3 -f wav damaged/wav.mp3
{ id3 1000; head -c 1000 /dev/zero; } > "damaged/only a tag.mp3"
{ id3 268435455; head -c 20000 good/stereo.mp3; } > "damaged/huge tag.mp3"
head -c 20011 good/stereo.mp3 > "damaged/cut off.mp3"
{ head -c 20000 good/stereo.mp3; head -c 4096 damaged/random.mp3; tail -c +24097 good/stereo.mp3; } > "damaged/overwritten.mp3"
cat good/stereo.mp3 good/48000.mp3 > "damaged/two rates.mp3"
cat good/stereo.mp3 "good/mono 22050.mp3" good/stereo.mp3 > "damaged/stereo and mono.mp3"
mkdir "damaged/folder.mp3"
mkfifo damaged/pipe.mp3

# Songs that end within a few frames of a noted place (every 32nd MP3 frame), with an old kind of tag
# after them. Jumping to the end of these is the hardest.
mkdir ends
for frames in 736 737 738 739; do # The encoder adds one more.
  ffmpeg -v error -y -f lavfi -i "aevalsrc='0.4*random(0)*sin(3*t)':s=44100:d=30" -frames:a $frames -ac 2 -q:a 2 -id3v2_version 0 -write_xing 0 ends/$frames.mp3
  { printf 'TAG'; head -c 125 /dev/zero; } >> ends/$frames.mp3
done

ffmpeg -v error -y -f lavfi -i "sine=frequency=330:sample_rate=44100:duration=60" -ac 2 -b:a 128k -write_xing 0 -id3v2_version 0 long/minute.mp3
for _ in $(seq 600); do cat long/minute.mp3; done > "long/10 hours.mp3"
