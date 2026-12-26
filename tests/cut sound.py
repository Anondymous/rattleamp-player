"""For gapless.sh. "cut FOLDER" makes one sound and cuts it into WAV files, as on a live album.
"compare FOLDER HEARD ORDER" checks that these pieces, in this order, were heard with nothing lost or
added in between. HEARD is what SDL wrote.
"after FOLDER HEARD PLACE" checks that the first piece begins at this byte of HEARD."""
import array, math, os, random, sys, wave

RATE = 44100
PIECES = [130001, 88200, 22050, 150000]

def whole():
    """Smooth noise, in which every moment is different."""
    chance = random.Random(5)
    level = [0.0] * 6
    sound = array.array("h")
    for i in range(sum(PIECES)):
        level[0] += (chance.uniform(-1, 1) - level[0]) * 0.15
        for j in range(1, 6): level[j] += (level[j - 1] - level[j]) * 0.3
        sound.append(int(max(-1, min(1, level[5] * 3)) * 20000))
    return sound

def pieces():
    sound, at = whole(), 0
    for size in PIECES:
        yield sound[at:at + size]
        at += size

job, folder = sys.argv[1:3]
if job == "cut":
    for number, piece in enumerate(pieces(), 1):
        with wave.open(os.path.join(folder, f"{number}.wav"), "wb") as file:
            file.setparams((1, 2, RATE, 0, "NONE", ""))
            file.writeframes(piece.tobytes())
    sys.exit()

cut = list(pieces())
if job == "after":
    place = int(sys.argv[4])
    heard = array.array("h", open(sys.argv[3], "rb").read()[place:])[::2]
    count = 20000
    if len(heard) < count + 100: sys.exit("too little was heard after the jump")
    apart = min(sum((heard[i + by] - cut[0][i]) ** 2 for i in range(100, count, 7)) for by in range(-50, 51))
    loud = sum(cut[0][i] ** 2 for i in range(100, count, 7))
    sys.exit("it is not the beginning of the piece" if apart > loud * 0.05 else 0)
want = array.array("h")
for number in sys.argv[4]: want.extend(cut[int(number) - 1])
both = array.array("h", open(sys.argv[3], "rb").read())
heard = both[::2]
if heard != both[1::2]: sys.exit("the pieces have one channel, but left and right are not the same")
# SDL plays silence before it. Find where the first second fits best.
def apart(at, start, count, step):
    return sum((heard[at + i] - want[start + i]) ** 2 for i in range(0, count, step)) / (count // step)
first = next(i for i, level in enumerate(heard) if abs(level) > 50)
at = min(range(max(0, first - 2000), first + 2000), key=lambda at: apart(at + 3000, 3000, 4000, 40))
if len(heard) - at < len(want) - 100: sys.exit(f"only {(len(heard) - at) / RATE:.2f} of {len(want) / RATE:.2f} seconds were heard")
loud = sum(level * level for level in want) / len(want)
# MP3 changes the sound a little. One frame too many or too few changes it a lot.
bad = [start for start in range(0, len(want) - 2000, 500) if apart(at + start, start, 500, 5) > loud * 0.05]
if bad: sys.exit(f"at {bad[0] / RATE:.3f} seconds, it is not what it should be (and in {len(bad)} places in all)")
