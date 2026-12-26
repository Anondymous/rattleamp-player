"""Draws the icon of Rattleamp.exe: the snake's head from the seek bar, on a tile. Usage: icon.py FILE.ico"""
import struct, sys, zlib

INK, CASE, LIGHT, RED, GOLD, CREAM = (51, 41, 29), (198, 182, 147), (246, 237, 214), (168, 68, 42), (217, 165, 91), (251, 241, 218)
SMOOTH = 4  # Each pixel is the average of this many by this many points.

def rounded(x, y, left, top, right, bottom, r):
    dx, dy = max(left + r - x, 0, x - right + r), max(top + r - y, 0, y - bottom + r)
    return left <= x <= right and top <= y <= bottom and dx * dx + dy * dy <= r * r

def ellipse(x, y, mx, my, rx, ry):
    return ((x - mx) / rx) ** 2 + ((y - my) / ry) ** 2 <= 1

def line(x, y, a, b, thick):
    (ax, ay), (bx, by) = a, b
    part = min(1, max(0, ((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2)))
    return (x - ax - part * (bx - ax)) ** 2 + (y - ay - part * (by - ay)) ** 2 <= thick * thick / 4

def head(x, y, more):
    """The neck comes in from the left. `more` makes room for the dark edge."""
    return ellipse(x, y, 43, 50, 25 + more, 22 + more) or (x < 43 and abs(y - 50) <= 13 + more)

def color(x, y):
    """At this point of a square of 100 by 100. None is see-through."""
    if not rounded(x, y, 2, 2, 98, 98, 20): return None
    if not rounded(x, y, 7, 7, 93, 93, 15): return INK
    if ellipse(x, y, 49, 41, 5.5, 5.5): return CREAM if ellipse(x, y, 51, 39, 2, 2) else INK
    if head(x, y, 0): return GOLD
    if head(x, y, 5): return INK
    if any(line(x, y, *ends, 5) for ends in [((66, 50), (78, 50)), ((78, 50), (87, 42)), ((78, 50), (87, 58))]): return RED
    return LIGHT if not rounded(x, y, 11, 11, 95, 95, 13) else CASE

def png(size):
    rows = b""
    for row in range(size):
        rows += b"\0"
        for column in range(size):
            points = [color((column + (i + 0.5) / SMOOTH) * 100 / size, (row + (j + 0.5) / SMOOTH) * 100 / size)
                      for i in range(SMOOTH) for j in range(SMOOTH)]
            seen = [point for point in points if point]
            mixed = [round(sum(point[i] for point in seen) / len(seen)) for i in range(3)] if seen else [0, 0, 0]
            rows += bytes(mixed + [round(255 * len(seen) / len(points))])
    def part(kind, data): return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)) + part(b"IDAT", zlib.compress(rows, 9)) + part(b"IEND", b"")

pictures = [(size, png(size)) for size in (16, 24, 32, 48, 64, 256)]
at = 6 + 16 * len(pictures)
with open(sys.argv[1], "wb") as file:
    file.write(struct.pack("<HHH", 0, 1, len(pictures)))
    for size, data in pictures:
        file.write(struct.pack("<BBBBHHII", size % 256, size % 256, 0, 0, 1, 32, len(data), at))
        at += len(data)
    for _, data in pictures: file.write(data)
