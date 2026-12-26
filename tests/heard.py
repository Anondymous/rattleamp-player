"""Checks what the speakers got: DECODED HEARD LEFT RIGHT. HEARD is what SDL wrote, and has to have the whole
song in it: every sample of the decoder's sound times LEFT or RIGHT, give or take 1."""
import array, struct, sys

decoded, heard = (open(name, "rb").read() for name in sys.argv[1:3])
rate, channels, _, trim = struct.unpack("<4I", decoded[:16])
song = array.array("h", decoded[16:])
if trim >> 31:
    # Without the silence that the encoder added. Any decoder is 529 samples late.
    before, after = trim >> 12 & 4095, trim & 4095
    song = song[(before + 529) * channels:len(song) - (after - 529) * channels]
if len(song) < rate * channels: sys.exit("there is hardly any sound to check")
heard = array.array("h", heard[:len(heard) // 4 * 4])
sides = []
for side, factor in enumerate(sys.argv[3:5]):
    sides.append(([sample * float(factor) for sample in song[side % channels::channels]], heard[side::2]))

def fits(at, start, count):
    return all(abs(got[at + i] - want[start + i]) <= 1.01 for want, got in sides for i in range(count))
# Where it starts, found by the loudest moment of its first second on a side that isn't silent.
want, got = max(sides, key=lambda side: max(map(abs, side[0][:rate])))
top = max(range(rate), key=lambda i: abs(want[i]))
if abs(want[top]) < 50: sys.exit("it is too quiet to check")
for i, sample in enumerate(got):
    at = i - top
    if abs(sample - want[top]) <= 1.01 and at >= 0 and at + len(want) <= len(got) and fits(at, 0, len(want)): sys.exit()
sys.exit("the song is not in what was heard")
