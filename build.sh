#!/bin/bash
# Builds build/rattleamp and its decoder. Rattle runs in its fast mode, which checks no proofs and
# promises no memory safety. So only the decoder, which is locked down, ever looks inside an MP3.
#
# RATTLE is the "rattle" folder of Rattle's source, with the compiler in it at build/rattle.
# By default that is where "setup/build compiler.sh" puts it.
set -euo pipefail
rattle=$(realpath -m "${RATTLE:-$HOME/rattleamp-build/source/rattle}")
cd "$(dirname "$0")"

[ -x "$rattle/build/rattle" ] || { echo "No Rattle compiler in $rattle/build. See README.md." >&2; exit 1; }
pkg-config --exists sdl2 SDL2_ttf || { echo "SDL is missing. See README.md." >&2; exit 1; }
echo "329779f0a72c8b2169e020ddbf358567543b20c96b0d7e5a84862dc86708d203  vendor/minimp3/minimp3.h
4247d373526e74d9ec5ae7a81dee201133d0679f500db9726fe6e54963e7d5ae  vendor/puff/puff.c
969b7be2a930db0cdcb19b0e5b29ae6741f5a8f663b6dba6d647e12ec60cfa8e  vendor/puff/puff.h" | sha256sum --check --quiet

out=build/parts
mkdir -p "$out"

# The decoder. -fwrapv: minimp3 counts on numbers that wrap around.
gcc -std=gnu11 -O2 -Wall -Wextra -fwrapv -fstack-protector-strong -static-pie decoder/decoder.c -o build/rattleamp-decoder -lm
cp assets/*.ttf build/
python3 -I "assets/plain skin.py" build/plain.wsz

# Each part of the program, and the parts that it uses. Rattle's library comes first.
order=(core os access heap global alloc std rattleamp)
declare -A uses=(
  [core]="" [os]="core" [access]="core os" [heap]="core access os" [global]="core" [alloc]="core global"
  [std]="core access alloc global heap os" [rattleamp]="core std"
)

# step STEP PART ARGUMENT... writes $out/PART.STEP
step() {
  "$rattle/build/rattle" "$1" --library-crates core,os,access,heap,global,alloc,std \
    --crate-name "$2" --output "$out/$2.$1" "${@:3}"
}

bodies=()
for part in "${order[@]}"; do
  root=$rattle/library/$part/src/lib.rt
  [ "$part" != rattleamp ] || root=src/main.rt
  # The library only changes when Rattle does.
  if [ "$part" = rattleamp ] || [ ! "$out/$part.object" -nt "$rattle/build/rattle" ]; then
    interfaces=()
    for used in ${uses[$part]}; do
      interfaces+=(--interface "$out/$used.interface" --codegen-interface "$out/$used.codegen-interface")
    done
    for each in interface codegen-interface bodies; do step "$each" "$part" "${interfaces[@]}" "$root"; done
    step object "$part" "$out/$part.bodies" "${bodies[@]}"
  fi
  bodies+=("$out/$part.bodies")
done

# C's side of the program: SDL, libc and the title bar. Then Rattle's linker joins the two.
objects=("${order[@]/#/$out/}")
objects=("${objects[@]/%/.object}")
step imports rattleamp "${objects[@]}"
cp "$out/rattleamp.imports" "$out/imports.o"
gcc -std=gnu11 -O2 -Wall -Wextra $(pkg-config --cflags sdl2 SDL2_ttf) -c window/window.c -o "$out/window.o"
gcc -std=gnu11 -O2 -Wall -Wextra -c decoder/start.c -o "$out/start.o"
gcc -std=gnu11 -O2 -Wall -Wextra -c window/wires.c -o "$out/wires.o"
gcc "$out/imports.o" "$out/window.o" "$out/start.o" "$out/wires.o" -o "$out/image" -Wl,--build-id=sha1 $(pkg-config --libs sdl2 SDL2_ttf) -lX11 -lXext
# SDL needs more stack than the 100 KiB that Rattle gives C by default.
step link rattleamp --unproved --foreign-stack 2097152 --image "$out/image" "${objects[@]}"
install -m 755 "$out/rattleamp.link" build/rattleamp
