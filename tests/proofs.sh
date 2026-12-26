#!/bin/bash
# Whether ./prove.sh would notice: plants one mistake at a time in a copy, and expects it to be refused. This takes
# about a minute for each, and needs the proof kit, so ./test.sh doesn't run it. Run it when a promise, a proof or
# the kit changes. Each copy stays in a new folder under build/tests/proofs, to look at.
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0
mkdir -p build/tests/proofs
copies=$(mktemp -d build/tests/proofs/run.XXXXXX) || exit 1
number=0
# plant WHAT WHERE FILE OLD NEW: OLD has to be in the file exactly once, and the refusal has to name WHERE.
plant() {
  number=$((number + 1))
  local copy=$copies/$number
  mkdir "$copy" && cp -r src specs proofs prove.sh "$copy/" || { failed=1; return; }
  python3 -I tests/plant.py "$copy/$3" "$4" "$5" || { echo "FAILED: can't plant: $1" >&2; failed=1; return; }
  if "$copy/prove.sh" > "$copy/said" 2>&1; then
    echo "FAILED: not noticed: $1" >&2; failed=1
  elif grep -qF -- "$2" "$copy/said"; then
    echo "Noticed: $1"
  else
    echo "FAILED: refused for another reason: $1" >&2; head -n 5 "$copy/said" >&2; failed=1
  fi
}

./prove.sh > /dev/null || { echo "FAILED: ./prove.sh refuses the code as it is" >&2; exit 1; }
plant "text without its zero" '`sdl-c_text` has goals' src/sdl.rt $'    copy.push(0);\n' ''
plant "text of any length" '`sdl-c_text` has goals' src/sdl.rt ' && copy.len() < MOST_TEXT' ''
plant "drawing in an area of any size" '`sdl-impl-Window-fill` has goals' src/sdl.rt \
  $'        assert!(area.is_small());\n' ''
plant "a window of any size" '`sdl-impl-Window-resize` has goals' src/sdl.rt 'width <= MOST_SIZE && ' ''
plant "a picture that is ended twice" 'mutably borrowed while it is already borrowed' src/sdl.rt \
  $'            SDL_DestroyTexture(texture);\n' $'            SDL_DestroyTexture(texture);\n            SDL_DestroyTexture(texture);\n'
plant "a decoder's path without its zero" '`process-impl-Process-start` has goals' src/process.rt $'        path.push(0);\n' ''
plant "a list read without looking" 'There is unsafe code' src/songs.rt \
  $'        self.list.get(place)\n' $'        Some(unsafe { self.list.get_unchecked(place) })\n'
plant "sound with a byte too many" '`mix-impl-Mix-apply` has goals' src/mix.rt \
  $'to_le_bytes());\n' $'to_le_bytes());\n                if frame == 7 { out.push(0); }\n'
plant "a frame that is not counted" '`player-impl-Player-queue` has goals' src/player.rt \
  'self.queued += frames as u64;' 'self.queued += frames.saturating_sub(1) as u64;'
plant "half a frame from the decoder" '`source-impl-Source-whole_frames` has goals' src/source.rt \
  'skipped as usize * size..(skipped + heard) as usize * size' 'skipped as usize * size..(skipped + heard) as usize * size + 1'
plant "a made-up picture" 'a field here is private' src/sdl.rt \
  'SDL_DestroyTexture(texture);' 'SDL_DestroyTexture(texture); SDL_DestroyTexture(Box::leak(Box::new(RawTexture { nothing: [] })));'
plant "heard more than was sent" '`ledger-impl-Ledger-told` has goals' src/ledger.rt 'heard > self.sent || ' ''
plant "a message that is longer than it says" '`wire-sound` has goals' src/wire.rt \
  $'    out.extend_from_slice(frames);\n' $'    out.extend_from_slice(frames);\n    out.push(0);\n'
plant "sound for Windows that is not counted" '`output-impl-Link-queue` has goals' src/output.rt \
  'if !self.ledger.send(frames, ahead) {' 'if frames > ahead {'
[ $failed = 0 ] && echo "Proofs: every planted mistake was noticed."
exit $failed
