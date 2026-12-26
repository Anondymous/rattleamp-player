#!/bin/bash
# Makes the "proof kit" that prove.sh needs, out of Rattle's own build. Only needed again if Rattle's version changes.
# Run it in Rattle's folder, after building the target "//rattleamp:rattleamp.dev" there with Bazel: a package
# "rattleamp" with a copy of src, specs and proofs, and this in its BUILD.bazel:
#   load("//bazel:rules.bzl", "rattle_library")
#   rattle_library(name = "rattleamp", root = "src/main.rt", const_eval = True, deps = ["//library/std"],
#                  specs = glob(["specs/*.antt"]), proofs = glob(["proofs/*.antt"]))
# usage: "make proof kit.sh" FOLDER
set -euo pipefail
kit=$(realpath -m "$1")
made=$PWD/bazel-bin/rattleamp/rattleamp.dev
[ -f "$made" ] && [ ! -e "$kit" ] || { echo "Build //rattleamp:rattleamp.dev first, and name a folder that isn't there yet." >&2; exit 1; }
mkdir -p "$kit"
for part in antt bazel library logic rattle; do cp -rL "$made.runfiles/_main/$part" "$kit/"; done
cp -rL "$made.runfiles/+call_table+call_table" "$kit/call_table"
# Its command, one argument in a line, without what is about Rattleamp.
grep -o "'--logic-hashes'.*" "$made" | grep -oE "'[^']*'" | tr -d "'" | sed 's#\.\./+call_table+call_table#call_table#' |
  sed '/^--spec$/,$d' > "$kit/trial arguments"
chmod -R u+w "$kit"
