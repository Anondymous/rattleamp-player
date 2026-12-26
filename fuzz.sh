#!/bin/bash
# Feeds the decoder damaged MP3s for some minutes (10 unless you say), to look for one that breaks it.
# Run it when anything in decoder/ or minimp3 changes. Run ./test.sh first, which makes the files it starts from.
# Needs clang and libclang-rt-18-dev. Put any file that it finds in tests/damaged/, so that test.sh keeps checking it.
set -euo pipefail
cd "$(dirname "$0")"
work=build/fuzz
mkdir -p "$work/found" "$work/seeds"
clang -std=gnu11 -g -O1 -fwrapv -DFUZZ -fsanitize=fuzzer,address,undefined -fno-sanitize-recover=all \
  tests/fuzz.c -o "$work/fuzz" -lm
for file in build/tests/good/*.mp3 build/tests/damaged/*.mp3 build/tests/tags/*.mp3 "build/tests/skins/only main.wsz" "build/tests/skins/4 bits in runs.wsz" build/tests/skins/{bad*.wsz,*.bmp}; do
  if [ -f "$file" ]; then head -c 30000 "$file" > "$work/seeds/$(basename "$file")"; fi
done
"$work/fuzz" -max_len=65536 -max_total_time=$((${1:-10} * 60)) -print_final_stats=1 \
  -artifact_prefix="$work/found/" "$work/seeds"
