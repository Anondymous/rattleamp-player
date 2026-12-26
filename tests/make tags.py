"""Makes MP3s with every kind of tag. Usage: make tags.py SOUND.mp3 FOLDER
Prints one line for each: the file, the title and the artist that belong to it."""
import os, struct, sys

sound = open(sys.argv[1], "rb").read()
folder = sys.argv[2]
os.makedirs(folder, exist_ok=True)

def seven(n): return bytes([n >> 21 & 127, n >> 14 & 127, n >> 7 & 127, n & 127])
def unsync(data):
    out = bytearray()
    for i, byte in enumerate(data):
        out.append(byte)
        if byte == 255 and (i + 1 == len(data) or data[i + 1] == 0 or data[i + 1] >= 0xE0): out.append(0)
    return bytes(out)
def text(words, encoding):
    return bytes([encoding]) + {0: lambda: words.encode("cp1252"), 1: lambda: b"\xff\xfe" + words.encode("utf-16-le"),
                                2: lambda: words.encode("utf-16-be"), 3: lambda: words.encode()}[encoding]()
def frame(version, name, data, about=0, plain=False):
    if version == 2: return name + struct.pack(">I", len(data))[1:] + data
    size = struct.pack(">I", len(data)) if version == 3 or plain else seven(len(data))
    return name + size + bytes([0, about]) + data
def tag(version, frames, flags=0, padding=100):
    body = frames + bytes(padding)
    return b"ID3" + bytes([version, 0, flags]) + seven(len(body)) + body
def names(version): return (b"TT2", b"TP1", b"PIC") if version == 2 else (b"TIT2", b"TPE1", b"APIC")

def make(name, title, artist, data):
    open(os.path.join(folder, name + ".mp3"), "wb").write(data)
    print(name, title, artist, sep="|")
def both(version, title, artist, encoding, **more):
    t, a, _ = names(version)
    return frame(version, t, text(title, encoding), **more) + frame(version, a, text(artist, encoding), **more)

for version in 2, 3, 4:
    for encoding in range(4):
        title, artist = ("Café Señorita", "Björk’s Band") if encoding == 0 else ("Привет ÿ 日本語 𝄞", "Ωmega")
        make(f"v2.{version} text {encoding}", title, artist, tag(version, both(version, title, artist, encoding)) + sound)
picture = bytes(range(256)) * 1200
for version in 2, 3, 4:
    make(f"v2.{version} after a picture", "After", "Picture", tag(version, frame(version, names(version)[2], picture) + both(version, "After", "Picture", 0)) + sound)
# ÿþ in UTF-16 has the bytes that unsynchronisation changes.
odd = both(3, "ÿ ÿÿ à", "Unsynced", 1)
make("v2.3 unsynced", "ÿ ÿÿ à", "Unsynced", tag(3, unsync(frame(3, b"APIC", b"\xff\xe0\xff\x00" * 50) + odd), 0x80, 0) + sound)
u = lambda name, words: frame(4, name, unsync(text(words, 1)), 0x02)
odd = both(2, "x" * 254, "Sized", 0) # Its size, 255, is followed by a zero.
make("v2.2 unsynced size", "x" * 254, "Sized", tag(2, unsync(odd), 0x80, 0) + sound)
make("v2.4 unsynced", "ÿ ÿÿ à", "Unsynced", tag(4, frame(4, b"APIC", unsync(b"\xff\xe0\xff\x00" * 50), 0x02) + u(b"TIT2", "ÿ ÿÿ à") + u(b"TPE1", "Unsynced"), 0x80) + sound)
make("v2.3 extended", "Extended", "Header", tag(3, struct.pack(">IHI", 6, 0, 0) + both(3, "Extended", "Header", 0), 0x40) + sound)
make("v2.4 extended", "Extended", "Header", tag(4, seven(6) + b"\x01\x00" + both(4, "Extended", "Header", 3), 0x40) + sound)
make("v2.4 plain sizes", "Plain", "Sizes", tag(4, frame(4, b"APIC", picture[:384], plain=True) + both(4, "Plain", "Sizes", 3)) + sound)
make("v2.4 plain sizes, less clear", "Plain", "Sizes", tag(4, frame(4, b"APIC", picture[:0x10203], plain=True) + both(4, "Plain", "Sizes", 3)) + sound)
make("v2.3 without a mark", "Größe", "Привет", tag(3, frame(3, b"TIT2", b"\1" + "Größe".encode("utf-16-le")) + frame(3, b"TPE1", b"\1" + "Привет".encode("utf-16-le"))) + sound)
make("v2.4 with an extra mark", "Größe", "Привет", tag(4, frame(4, b"TIT2", b"\2\xfe\xff" + "Größe".encode("utf-16-be")) + frame(4, b"TPE1", b"\2\xff\xfe" + "Привет".encode("utf-16-le"))) + sound)
make("v2.3 packed", "", "Clear", tag(3, frame(3, b"TIT2", b"\0\0\0\6\0packed", 0x80) + frame(3, b"TPE1", text("Clear", 0))) + sound)
make("v2.3 in a group", "Grouped", "Together", tag(3, both(3, "Grouped", "Together", 0).replace(b"\0\0\0Grouped", b"\0\x20\7\0Grouped").replace(b"\0\0\0\x08", b"\0\0\0\x09", 1)) + sound)
make("v2.4 encrypted", "", "Clear", tag(4, frame(4, b"TIT2", b"\1secret", 0x04) + frame(4, b"TPE1", text("Clear", 3))) + sound)
make("v2.4 packed", "", "Clear", tag(4, frame(4, b"TIT2", b"\0packed", 0x08) + frame(4, b"TPE1", text("Clear", 3))) + sound)
make("v2.3 two titles", "First", "Artist", tag(3, frame(3, b"TIT2", text("First", 0)) + frame(3, b"TIT2", text("Second", 0)) + frame(3, b"TPE1", text("Artist", 0))) + sound)
make("v2.4 extras", "Extras", "Before", tag(4, frame(4, b"TIT2", b"\x07" + seven(7) + text("Extras", 3), 0x41) + frame(4, b"TPE1", text("Before", 3))) + sound)
make("v2.3 encrypted", "", "Clear", tag(3, frame(3, b"TIT2", b"\x01secret", 0x40) + frame(3, b"TPE1", text("Clear", 0))) + sound)
make("v2.4 two values", "First", "One", tag(4, both(4, "First\0Second", "One\0Two", 3)) + sound)
make("v2.3 title only", "Alone", "", tag(3, frame(3, b"TIT2", text("Alone", 0))) + sound)
make("v2.4 long", "é" * 127, "日" * 85, tag(4, both(4, "é" * 500, "日" * 500, 3)) + sound)
make("v2.3 long", "é" * 127, "𝄞" * 63, tag(3, both(3, "é" * 500, "𝄞" * 500, 1)) + sound)
make("v2.3 half letters", "ab", "x", tag(3, frame(3, b"TIT2", b"\x01\xff\xfe" + b"a\0\x00\xd8b\0\x00\xdc") + frame(3, b"TPE1", text("x", 0))) + sound)
make("v1", "", "", sound + b"TAG" + b"Old Title".ljust(30, b"\0") + b"Old Artist".ljust(30) + bytes(65))
make("no tag", "", "", sound)
for version, album, year in (2, b"TAL", b"TYE"), (3, b"TALB", b"TYER"), (4, b"TALB", b"TYER"):
    make(f"info v2.{version}", "A Song", "A Band", tag(version, frame(version, year, text("1987", 0)) + frame(version, album, text("An Album", 1)) + both(version, "A Song", "A Band", 0)) + sound)
make("info v2.4 date", "A Song", "", tag(4, frame(4, b"TIT2", text("A Song", 3)) + frame(4, b"TDRC", text("2004-05-01", 3))) + sound)
make("info v1", "A Song", "A Band", sound + b"TAG" + b"A Song".ljust(30, b"\0") + b"A Band".ljust(30, b"\0") + b"An Album".ljust(30, b"\0") + b"1987" + bytes(31))
# Damage: none of these has a title, and none may hang or crash the reader.
make("bad empty", "", "", b"")
make("bad cut", "", "", tag(3, both(3, "Cut", "Off", 0))[:19])
make("bad huge", "", "", b"ID3\x03\0\0\x7f\x7f\x7f\x7f" + b"APIC\xff\xff\xff\xff\0\0" + bytes(100))
make("bad version", "", "", b"ID3\x09\0\0" + seven(100) + bytes(100))
make("bad extended", "", "", b"ID3\x04\0\x40" + seven(100) + bytes(100))
