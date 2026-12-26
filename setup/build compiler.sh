#!/bin/bash
# Builds the Rattle compiler inside WSL. Everything goes in ~/rattleamp-build; nothing outside it changes.
# It needs no access to Windows drives: "build compiler.cmd" passes it in and saves what it prints.

commit=3237c1496bb7566637d2bacf51c67d8c984d4e56
top=$HOME/rattleamp-build
heartbeat=

say() { echo "[$(date '+%a %H:%M:%S')] $*"; }

available_memory() { awk '/MemAvailable/ {print int($2/1048576)}' /proc/meminfo; }

# Runs however the build ends, so that the log always says how it went.
finish() {
  local code=$?
  [ -z "$heartbeat" ] || kill "$heartbeat" 2> /dev/null || true
  if [ "$code" = 0 ]; then say "FINISHED OK"; else say "FAILED with code $code"; fi
}

install_rustup() {
  local url=https://static.rust-lang.org/rustup/archive/1.29.4/x86_64-unknown-linux-gnu/rustup-init
  local sha256=dd881cd289f588cae10e098b675fe77e2dc66cba7246a2ef2381f33a0f363c13
  say "Getting Rust's installer from rust-lang.org"
  curl -fsSL --retry 5 -o rustup-init "$url"
  echo "$sha256  rustup-init" | sha256sum --check --quiet
  chmod +x rustup-init
  ./rustup-init -y --quiet --no-modify-path --profile minimal --default-toolchain none
}

get_source() {
  say "Getting Rattle's source"
  rm -rf source
  git init -q source
  git -C source remote add origin https://github.com/anthropics/rattle.git
  git -C source fetch -q --depth 1 origin "$commit"
  git -C source checkout -q FETCH_HEAD
}

main() {
  set -euo pipefail
  trap finish EXIT
  mkdir -p "$top"
  cd "$top"
  exec 9> lock
  flock -n 9 || { say "Another build is already running."; exit 1; }
  export RUSTUP_HOME=$top/rustup CARGO_HOME=$top/cargo PATH=$top/cargo/bin:$PATH
  export RUSTUP_INIT_SKIP_PATH_CHECK=yes

  say "Start: $(nproc) threads, $(available_memory) GB memory free"
  command -v gcc > /dev/null || { say "gcc is missing. README.md says how to install it."; exit 1; }
  [ -x cargo/bin/rustup ] || install_rustup
  [ "$(git -C source rev-parse HEAD 2> /dev/null)" = "$commit" ] || get_source

  say "Getting the exact Rust version that Rattle needs"
  (cd source/antt && rustup toolchain install --no-self-update && rustup target add x86_64-unknown-linux-musl)

  # Neither the notes nor the build may hold the lock (9) once this script ends.
  while sleep 300; do say "still working: $((SECONDS / 60)) min, $(available_memory) GB memory free"; done 9>&- &
  heartbeat=$!
  say "Building the compiler. It can be silent for an hour, apart from a note every 5 minutes."
  cd source/rattle
  ./bootstrap.sh 9>&-
  say "Built in $((SECONDS / 60)) minutes"
}

# bash reads this file from stdin, so main has to be read whole before it starts, and may not read stdin.
main < /dev/null 2>&1
