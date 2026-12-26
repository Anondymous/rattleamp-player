#!/bin/bash
# Has CBMC check the parts of Rattleamp.exe that count and read bytes, for every input there can be. Needs the
# package `cbmc`. "What is proven.md" says what this shows.
set -euo pipefail
cd "$(dirname "$0")"
command -v cbmc > /dev/null || { echo "This needs CBMC: apt-get install cbmc" >&2; exit 1; }
# check WHAT FILES... : from any state and with any input, no access outside of an array, no overflow, no false `assert`.
check() {
  echo "Checking $1"
  said=$(cbmc "check $1.c" "${@:2}" --bounds-check --pointer-check --unsigned-overflow-check --signed-overflow-check \
    --conversion-check --div-by-zero-check --unwinding-assertions 2>&1) && return
  echo "$said" | grep -E "FAILURE|rror" | head >&2
  echo "FAILED: $1" >&2; exit 1
}
check ring ring.c -DRING_SIZE=8 --unwind 24
check wire wire.c --unwind 12
check inbox wire.c -DWIRE_MOST_SOUND=16 -DINBOX_SIZE=64 --unwind 70
check turn turn.c --unwind 2
echo "Every check of the Windows sound holds."
