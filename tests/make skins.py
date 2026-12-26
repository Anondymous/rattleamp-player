"""Makes Winamp skins for the tests, in every form that they come in. Usage: make skins.py FOLDER
Every part of `tests/sprites.txt` gets its own flat color, which has nothing to do with any real skin.
Beside each skin that can be read, NAME.sheet holds what the decoder should send for it. colors.txt
says which color each part got."""
import os, random, struct, sys, zipfile

folder = sys.argv[1]
os.makedirs(folder, exist_ok=True)

# The same places as in decoder/skin.c: the pictures, and where each goes in the sheet.
SLOTS = [("titlebar", 0, 0, 344, 87), ("main", 0, 87, 275, 116), ("pledit", 0, 203, 280, 186), ("posbar", 0, 389, 307, 10),
         ("text", 0, 399, 155, 74), ("numbers", 160, 399, 108, 13), ("playpaus", 160, 412, 48, 9), ("monoster", 160, 421, 56, 24),
         ("cbuttons", 160, 445, 136, 36), ("volume", 344, 0, 68, 433), ("balance", 412, 0, 68, 433), ("shufrep", 480, 0, 92, 85)]
SIZES = {name: (w, h) for name, x, y, w, h in SLOTS}

class Picture:
    def __init__(self, w, h, color=(0, 0, 0)):
        self.w, self.h, self.rows = w, h, [[color] * w for _ in range(h)]
    def fill(self, x, y, w, h, color):
        for row in self.rows[y:y + h]: row[x:x + w] = [color] * len(row[x:x + w])

def color_of(number):
    """A color for each number. No two are the same, and each survives being kept in 5 bits a part."""
    step = lambda n: (n * 255 // 31)
    return step(number % 32), step(number * 7 // 32 % 32), step((number * 5 + 3) % 32)

def flat_pictures():
    pictures = {name: Picture(w, h) for name, (w, h) in SIZES.items()}
    here = os.path.dirname(os.path.abspath(__file__))
    for number, line in enumerate(open(os.path.join(here, "sprites.txt"))):
        name, picture, x, y, w, h = line.split()
        pictures[picture].fill(int(x), int(y), int(w), int(h), color_of(number + 1))
    return pictures

def bmp(picture, bits=24, top_down=False, runs=False, masks=None, old=False):
    rows = picture.rows if top_down else picture.rows[::-1]
    colors, body = [], b""
    if bits <= 8:
        colors = sorted({color for row in rows for color in row})
        assert len(colors) <= 1 << bits, f"{len(colors)} colors"
        number = {color: i for i, color in enumerate(colors)}
    for row in rows:
        if runs:
            at = 0
            while at < len(row):
                count = 1
                while at + count < len(row) and count < 255 and row[at + count] == row[at]: count += 1
                value = number[row[at]]
                body += bytes([count, value if bits == 8 else value * 17])
                at += count
            body += b"\0\0"
            continue
        if bits <= 8:
            line, packed = [number[color] for color in row], bytearray()
            for i in range(0, len(line), 8 // bits):
                byte = 0
                for j, value in enumerate(line[i:i + 8 // bits]): byte |= value << (8 - bits - j * bits)
                packed.append(byte)
        elif bits == 16:
            five = lambda part: (part * 31 + 127) // 255
            green = (lambda part: part * 63 // 255) if masks else five
            packed = b"".join(struct.pack("<H", five(r) << (11 if masks else 10) | green(g) << 5 | five(b)) for r, g, b in row)
        else:
            packed = b"".join(bytes((b, g, r)) + bytes(bits // 8 - 3) for r, g, b in row)
        body += bytes(packed) + bytes(-len(packed) % 4)
    if runs: body += b"\0\1"
    table = b"".join(bytes((b, g, r)) + (b"" if old else b"\0") for r, g, b in colors)
    if old:
        table += bytes(3 * (1 << bits) - len(table)) if bits <= 8 else b""
        header = struct.pack("<IHHHH", 12, picture.w, picture.h, 1, bits)
    else:
        packing = 3 if masks else (1 if bits == 8 else 2) if runs else 0
        header = struct.pack("<IiiHHIIiiII", 40, picture.w, -picture.h if top_down else picture.h, 1, bits, packing, len(body), 0, 0, len(colors), 0)
        if masks: header += struct.pack("<III", *masks)
    start = 14 + len(header) + len(table)
    return b"BM" + struct.pack("<IHHI", start + len(body), 0, 0, start) + header + table + body

LIST_COLORS = [(1, 250, 2), (250, 251, 3), (4, 5, 60), (7, 8, 200)]
PLEDIT = "[Text]\r\nNormal=#{}\r\nCurrent = {}\r\nNormalBG=#{}\r\nSelectedBG=#{}\r\nFont=Arial\r\n".format(*("%02X%02x%02X" % color for color in LIST_COLORS))
SPECTRUM = [(i * 10, 255 - i, i) for i in range(24)]
VISCOLOR = "".join(f"{r},{g}, {b}, // color {i}\r\n" for i, (r, g, b) in enumerate(SPECTRUM))

def sheet(pictures, extended=False, texts=True):
    """What the decoder should send."""
    out = b"RSK1"
    pixels = bytearray(640 * 512 * 3)
    for name, x, y, w, h in SLOTS:
        picture = pictures.get(name) or (pictures.get("volume") if name == "balance" else None)
        if picture is None:
            out += bytes(4)
            continue
        w, h = min(w, picture.w), min(h, picture.h)
        out += struct.pack("<HH", w, h)
        for row in range(h):
            at = ((y + row) * 640 + x) * 3
            pixels[at:at + w * 3] = b"".join(bytes(color) for color in picture.rows[row][:w])
    out += bytes([extended, 0, 0, 0])
    for color in LIST_COLORS + SPECTRUM: out += bytes((1, *color)) if texts else bytes(4)
    return out + bytes(pixels)

def write(name, files, expected=None, packing=zipfile.ZIP_DEFLATED, before=b"", after=b""):
    path = os.path.join(folder, name + ".wsz")
    with zipfile.ZipFile(path, "w", packing) as zipped:
        for file, data in files: zipped.writestr(file, data)
        zipped.comment = after
    if before: open(path, "r+b").write(before + open(path, "rb").read())
    if expected: open(os.path.join(folder, name + ".sheet"), "wb").write(expected)

def files(pictures, rename=lambda name: name + ".bmp", texts=True, **form):
    listed = [(rename(name), bmp(picture, **form)) for name, picture in pictures.items()]
    return listed + ([(rename("pledit")[:-3] + "txt", PLEDIT), (rename("viscolor")[:-3] + "txt", VISCOLOR)] if texts else [])

flat = flat_pictures()
with open(os.path.join(folder, "colors.txt"), "w") as list_of_colors:
    for number, line in enumerate(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "sprites.txt"))):
        print(line.split()[0], *color_of(number + 1), file=list_of_colors)
write("flat", files(flat), sheet(flat))
write("stored", files(flat), sheet(flat), zipfile.ZIP_STORED)
write("Capitals In A Folder", files(flat, lambda name: "My Skin/" + name.title() + ".BMP"), sheet(flat))
write("backslashes", files(flat, lambda name: "deep\\skin\\" + name.upper() + ".Bmp"), sheet(flat))
write("comment and junk", files(flat), sheet(flat), before=b"junk" * 100, after=b"A comment PK\5\6 with a trap, and more words after it")
write("8 bits", files(flat, bits=8), sheet(flat))
write("8 bits in runs", files(flat, bits=8, runs=True), sheet(flat))
write("8 bits, old", files(flat, bits=8, old=True), sheet(flat))
write("24 bits, old", files(flat, old=True), sheet(flat))
write("32 bits, top down", files(flat, bits=32, top_down=True), sheet(flat))
write("16 bits", files(flat, bits=16), sheet(flat))
# Single pictures, for fuzz.sh to start from.
for name, form in {"24": {}, "8": dict(bits=8), "8 runs": dict(bits=8, runs=True), "16": dict(bits=16), "32": dict(bits=32, top_down=True), "old": dict(bits=8, old=True)}.items():
    open(os.path.join(folder, name + ".bmp"), "wb").write(bmp(flat["posbar"], **form))
few = {name: Picture(w, h, (255, 0, 0)) for name, (w, h) in SIZES.items()}
for i, picture in enumerate(few.values()):
    for x in range(0, picture.w, 3): picture.fill(x, x % 7, 1, 4, (0, 255, 255))
write("1 bit", files(few, bits=1), sheet(few))
write("4 bits", files(few, bits=4), sheet(few))
for name, form in {"1": dict(bits=1), "4 runs": dict(bits=4, runs=True)}.items():
    open(os.path.join(folder, name + ".bmp"), "wb").write(bmp(few["posbar"], **form))
write("4 bits in runs", files(few, bits=4, runs=True), sheet(few))
write("16 bits with 6 for green", files(few, bits=16, masks=(0xF800, 0x7E0, 0x1F)), sheet(few))
extended = [(("nums_ex.bmp" if name == "numbers.bmp" else name), data) for name, data in files(flat)]
write("more digits", extended + [("numbers.bmp", bmp(few["numbers"]))], sheet(flat, extended=True))
no_balance = {name: picture for name, picture in flat.items() if name != "balance"}
write("no balance", files(no_balance), sheet(no_balance))
only = {"main": flat["main"]}
write("only main", files(only, texts=False), sheet(only, texts=False))
no_knobs = dict(flat, posbar=Picture(248, 10, (1, 2, 200)), balance=Picture(68, 420, (3, 200, 5)))
write("no knobs", files(no_knobs), sheet(no_knobs))
odd = dict(flat, volume=Picture(68, 420, (9, 99, 199)), text=Picture(200, 18, (1, 2, 3)), main=Picture(300, 200, (50, 60, 70)))
write("other sizes", files(odd), sheet(odd))
write("two of one", [("deep/main.bmp", bmp(few["main"]))] + files(flat) + [("a/b/main.bmp", bmp(few["main"]))], sheet(flat))
write("the same one twice", [("MAIN.BMP", bmp(few["main"]))] + files(flat), sheet(flat))
write("one damaged", files(flat) + [("x/main.bmp", b"BM nothing")], sheet(flat))

# Hostile ones. None can be read, apart from the last few, which keep only what is good.
write("bad no pictures", [("readme.txt", "hello")])
write("bad empty", [])
write("bad huge", [("main.bmp", bytes(1 << 30))])
write("bad many", [(f"{i}/main.bmp", bytes(1 << 21)) for i in range(60)])
write("bad size", [("main.bmp", b"BM" + struct.pack("<IHHIIiiHHIIiiII", 0, 0, 0, 54, 40, 60000, 60000, 1, 24, 0, 0, 0, 0, 0, 0) + bytes(100))])
write("bad height", [("main.bmp", b"BM" + struct.pack("<IHHIIiiHHIIiiII", 0, 0, 0, 54, 40, 10, -2**31, 1, 24, 0, 0, 0, 0, 0, 0) + bytes(100))])
good = open(os.path.join(folder, "flat.wsz"), "rb").read()
for name, data in {"bad nothing": b"", "bad cut": good[:-1000], "bad text": b"This is not a zip. " * 100, "bad only an end": b"PK\5\6" + b"\xff" * 18}.items():
    open(os.path.join(folder, name + ".wsz"), "wb").write(data)
chance = random.Random(1)
for number in range(40):
    data = bytearray(good)
    where = range(len(good) - 1500, len(good)) if number % 2 else range(len(good))
    for _ in range(20): data[chance.choice(where)] = chance.randrange(256)
    open(os.path.join(folder, f"changed {number}.wsz"), "wb").write(data)
