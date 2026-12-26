#!/bin/bash
# Has Rattle check that Rattleamp's own code is memory safe, and what else "What is proven.md" says. It takes what
# src/sdl.rt and src/process.rt promise about C at its word.
#
# This is what Rattle calls a trial: it checks every function's proof, and gives no verdict on a finished program.
# KIT is the "proof kit": Rattle's compiler with its checked logic, and what its library promises. README.md says
# where to get it.
set -euo pipefail
kit=$(realpath -m "${KIT:-$HOME/rattleamp-build/proof kit}")
here=$(cd "$(dirname "$0")" && pwd)
[ -x "$kit/rattle" ] && [ -f "$kit/trial arguments" ] || { echo "No proof kit in $kit. See README.md." >&2; exit 1; }

# Two rules that the proofs rest on, and can't check themselves.
cd "$here"
if grep -rnE '\bunsafe\b' src | grep -vE '^src/(sdl|process)\.rt:[0-9]+:unsafe extern "C" \{$|^[^:]*:[0-9]+:\s*//'; then
  echo "There is unsafe code. Rattleamp has none but the lists of C functions." >&2; exit 1
fi
if grep -vE '^(//!.*|#\[repr\(C\)\]|pub struct Raw[A-Za-z]+ \{ nothing: \[u8; 0\] \}|)$' src/sdl/handle.rt; then
  echo "src/sdl/handle.rt can only have the bare names of SDL's things." >&2; exit 1
fi

state=$here/build/proof
rm -rf "$state"
mkdir -p "$state"
mapfile -t arguments < "$kit/trial arguments"
proofs=()
for file in "$here"/proofs/*.antt; do proofs+=(--antt "$(basename "$file")=$file"); done
cd "$kit"
./rattle theorem --threads "$(nproc)" --untracked --output "$state/theorem" --trial --crate-name rattleamp \
  "${arguments[@]}" --spec "Lib.antt=$here/specs/Lib.antt" "${proofs[@]}" "$here/src/main.rt"
echo "Every proof holds, if what src/sdl.rt and src/process.rt promise about C is true."
