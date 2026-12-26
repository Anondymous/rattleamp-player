# usage: plant.py FILE OLD NEW: replaces OLD, which has to be in the file exactly once.
import sys

path, old, new = sys.argv[1:]
with open(path, encoding="utf-8") as file:
    text = file.read()
if text.count(old) != 1:
    sys.exit(f"found {text.count(old)} times in {path}: {old!r}")
with open(path, "w", encoding="utf-8") as file:
    file.write(text.replace(old, new))
