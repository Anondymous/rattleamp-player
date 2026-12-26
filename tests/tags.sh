#!/bin/bash
# The title and artist that the decoder finds in every kind of tag.
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0
fail() { echo "FAILED: $*" >&2; failed=1; }
folder=build/tests/tags
rm -rf $folder
python3 -I "tests/make tags.py" build/tests/good/stereo.mp3 $folder > build/tests/tags.txt || exit 1

field() { tail -c +$1 build/tests/tags.raw | head -c 256 | tr -d '\0'; }
while IFS='|' read -r name title artist; do
  timeout 2 build/rattleamp-decoder tags < "$folder/$name.mp3" > build/tests/tags.raw || fail "$name: exit $?"
  [ "$(stat -c %s build/tests/tags.raw)" = 512 ] || fail "$name: $(stat -c %s build/tests/tags.raw) bytes"
  [ "$(field 1)" = "$title" ] || fail "$name: the title is \"$(field 1)\""
  [ "$(field 257)" = "$artist" ] || fail "$name: the artist is \"$(field 257)\""
done < <(grep -v '^info' build/tests/tags.txt)
# The old kind of tag is at the end of the file, and is found from there.
tail -c 128 $folder/v1.mp3 | build/rattleamp-decoder tags > build/tests/tags.raw
[ "$(field 1)/$(field 257)" = "Old Title/Old Artist$(printf '%20s' '')" ] || fail "v1: $(field 1)/$(field 257)"

# For song info, the album and the year too, from each version.
info() {
  build/rattleamp-decoder info < "$1" > build/tests/tags.raw || fail "$1: exit $? for info"
  [ "$(stat -c %s build/tests/tags.raw)" = 1024 ] || fail "$1: $(stat -c %s build/tests/tags.raw) bytes for info"
  got="$(field 1)|$(field 257)|$(field 513)|$(field 769)"
  [ "$got" = "$2" ] || fail "$1: the info is \"$got\""
}
for version in 2 3 4; do info "$folder/info v2.$version.mp3" "A Song|A Band|An Album|1987"; done
info "$folder/info v2.4 date.mp3" "A Song|||2004-05-01"
info "$folder/no tag.mp3" "|||"
tail -c 128 "$folder/info v1.mp3" > build/tests/old.tag
info build/tests/old.tag "A Song|A Band|An Album|1987"

[ $failed = 0 ] && echo "Tags: all tests passed."
exit $failed
