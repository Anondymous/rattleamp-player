#!/bin/bash
# What the decoder sends for a Winamp skin, in every form that skins come in, and for hostile ones.
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0
fail() { echo "FAILED: $*" >&2; failed=1; }
folder=build/tests/skins
sent=build/tests/skin
rm -rf $folder
python3 -I "tests/make skins.py" $folder || exit 1

checked=build/tests/checked-decoder
gcc -std=gnu11 -g -O1 -fwrapv -DFUZZ -DREPLAY -fsanitize=address,undefined -fno-sanitize-recover=all tests/fuzz.c -o $checked -lm || exit 1
count=0
for file in $folder/*.wsz; do
  name=$(basename "$file" .wsz)
  timeout 2 build/rattleamp-decoder skin < "$file" > $sent
  code=$?
  if [ -e "$folder/$name.sheet" ]; then
    cmp -s $sent "$folder/$name.sheet" || fail "$name: not what it should be (exit code $code)"
    count=$((count + 1))
  elif [[ $name == bad* ]]; then
    [ $code = 1 ] && [ ! -s $sent ] || fail "$name: exit code $code and $(stat -c %s $sent) bytes"
  else
    [ $code/$(stat -c %s $sent) = 0/983208 ] || [ $code/$(stat -c %s $sent) = 1/0 ] || fail "$name: exit code $code"
  fi
  timeout 60 $checked "$file" || fail "$name: the checked decoder stopped"
done
[ $count -ge 20 ] || fail "only $count skins could be compared"
# Neither a song nor something endless is a skin.
build/rattleamp-decoder skin < build/tests/good/stereo.mp3 > $sent
[ $? = 1 ] && [ ! -s $sent ] || fail "a song passed for a skin"
timeout 5 build/rattleamp-decoder skin < /dev/zero > $sent
[ $? = 1 ] && [ ! -s $sent ] || fail "endless zeros did not end"

[ $failed = 0 ] && echo "Skins: all tests passed."
exit $failed
