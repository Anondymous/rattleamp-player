"""Draws plain.wsz: our own skin of flat shapes, in Rattleamp's colors. When a Winamp skin lacks a
picture, the one from here is used. build.sh runs this. Usage: plain skin.py plain.wsz"""
import struct, sys, zipfile

INK, CASE, LIGHT, DARK, KEY = (51, 41, 29), (198, 182, 147), (246, 237, 214), (143, 128, 97), (211, 197, 164)
RED, SCREEN, LIST = (168, 68, 42), (170, 183, 143), (39, 31, 23)

class Picture:
    def __init__(self, w, h, color=CASE):
        self.rows = [[color] * w for _ in range(h)]
    def fill(self, x, y, w, h, color):
        for row in self.rows[y:y + h]: row[x:x + w] = [color] * w
    def key(self, x, y, w, h, down=False, face=KEY):
        """A raised box, or a pressed one."""
        self.fill(x, y, w, h, INK)
        self.fill(x + 1, y + 1, w - 2, h - 2, DARK if down else LIGHT)
        self.fill(x + 2, y + 2, w - 3, h - 3, LIGHT if down else DARK)
        self.fill(x + 2, y + 2, w - 4, h - 4, face)
    def sunken(self, x, y, w, h, color):
        self.fill(x, y, w, h, INK)
        self.fill(x + 1, y + 1, w - 2, h - 2, color)
    def draw(self, x, y, shape, color=INK):
        for down, line in enumerate(shape):
            for right, dot in enumerate(line):
                if dot != " ": self.rows[y + down][x + right] = color

# Each letter is 5 rows of 4 dots, as 5 hexadecimal digits.
LETTERS = [dict(zip("ABCDEFGHIJKLMNOPQRSTUVWXYZ\"@", "69F99 E9E9E 78887 E999E F8E8F F8E88 78B97 99F99 E444E 11196 9ACA9 8888F 9FF99 9DDB9 69996 E9E88 699A5 E9EA9 7861E E4444 99996 99966 99FF9 96669 99644 F124F AA000 69B87".split())),
           dict(zip("0123456789… .:()-'!_+\\/[]^&%,=$#".replace(" ", ""), "69996 26227 6924F E161E 99F11 F8E1E 68E96 F1244 69696 69716 0000A 00004 04040 24442 42224 00F00 44000 44404 0000F 04E40 84421 12448 64446 62226 4A000 4A4A5 91249 00044 0F0F0 7A652 AFAFA".split())),
           dict(zip("ÅÖÄ?*", "469F9 90696 969F9 E1604 A4E4A".split()))]
SIGNS = {"previous": ["#  ##", "# ###", "#####", "# ###", "#  ##"], "play": ["##   ", "#### ", "#####", "#### ", "##   "],
         "pause": ["## ##"] * 5, "stop": ["#####"] * 5, "next": ["##  #", "### #", "#####", "### #", "##  #"],
         "eject": ["  #  ", " ### ", "#####", "     ", "#####"]}
SMALL = {"menu": ["#####", "     ", "#####", "     ", "#####"], "minimize": ["     "] * 4 + ["#####"],
         "shade": ["#####", "#####", "     ", "     ", "     "], "whole": ["#####", "#   #", "#   #", "#   #", "#####"], "close": ["#   #", " # # ", "  #  ", " # # ", "#   #"]}

def shape(code):
    return ["".join("#" if int(digit, 16) >> bit & 1 else " " for bit in (3, 2, 1, 0)) for digit in code]
def write(picture, x, y, words, color=INK):
    for i, letter in enumerate(words):
        for row in LETTERS:
            if letter in row: picture.draw(x + i * 5, y, shape(row[letter]), color)

main = Picture(275, 116)
main.sunken(9, 21, 93, 45, SCREEN)
main.sunken(108, 21, 160, 15, SCREEN)
main.sunken(109, 41, 19, 10, SCREEN)
main.sunken(154, 41, 14, 10, SCREEN)
write(main, 130, 44, "KBPS")
write(main, 170, 44, "KHZ")

titlebar = Picture(344, 87)
for y in 0, 15, 29, 42, 57, 72:
    titlebar.fill(27, y, 275, 14, DARK if y == 15 else CASE)
    for line in 4, 7, 10: titlebar.fill(45, y + line, 220, 1, DARK)
    titlebar.fill(135, y, 60, 14, CASE)
    write(titlebar, 142, y + 5, "RATTLEAMP")
for name, x, y, down_x, down_y in ("menu", 0, 0, 0, 9), ("minimize", 9, 0, 9, 9), ("close", 18, 0, 18, 9), ("shade", 0, 18, 9, 18):
    for at_x, at_y, color in (x, y, KEY), (down_x, down_y, LIGHT):
        titlebar.fill(at_x, at_y, 9, 9, INK)
        titlebar.fill(at_x + 1, at_y + 1, 7, 7, color)
        titlebar.draw(at_x + 2, at_y + 2, SMALL[name])
# Mini mode: the name, a small screen for the time, signs to press, and a small slider.
for y in 29, 42:
    titlebar.fill(27, y, 275, 14, CASE if y == 29 else DARK)
    write(titlebar, 27 + 22, y + 5, "RATTLEAMP")
    for line in 4, 7, 10: titlebar.fill(27 + 74, y + line, 48, 1, DARK if y == 29 else CASE)
    titlebar.sunken(27 + 125, y + 1, 35, 12, SCREEN)
    for dot in 6, 8: titlebar.fill(27 + 145, y + dot, 1, 1, INK)
    for name, x in ("previous", 170), ("play", 178), ("pause", 188), ("stop", 197), ("next", 206), ("eject", 217):
        titlebar.draw(27 + x, y + 5, SIGNS[name])
for x, color in (0, KEY), (9, LIGHT):
    titlebar.fill(x, 27, 9, 9, INK)
    titlebar.fill(x + 1, 28, 7, 7, color)
    titlebar.draw(x + 2, 29, ["#####", "#   #", "#   #", "#   #", "#####"])
titlebar.sunken(0, 37, 17, 5, DARK)
titlebar.fill(17, 36, 9, 7, RED)
for x, at in (6, 0), (244, 9), (264, 18):
    for y in 0, 15:
        for row in range(9): titlebar.rows[y + 3 + row][27 + x:27 + x + 9] = titlebar.rows[row][at:at + 9]
titlebar.fill(304, 0, 40, 87, SCREEN)
for i, letter in enumerate("OAIDV"):
    y = (4, 12, 19, 26, 34)[i]
    write(titlebar, 306, y, letter)
    write(titlebar, 306 + 8 * i, y + 44, letter, RED)

cbuttons = Picture(136, 36)
for i, name in enumerate(SIGNS):
    w, h = (22 if i > 3 else 23), (16 if name == "eject" else 18)
    for down in 0, 1:
        cbuttons.key(23 * i if i < 5 else 114, h * down, w, h, down, RED if name == "play" else KEY)
        cbuttons.draw((23 * i if i < 5 else 114) + 9, h * down + h // 2 - 2, SIGNS[name], LIGHT if name == "play" else INK)

def words(picture, x, y, w, h, text, down=False, lit=False, lamp=True):
    picture.key(x, y, w, h, down)
    if lamp: picture.fill(x + 4, y + h // 2 - 1, 3, 3, RED if lit else DARK)
    write(picture, x + (9 if lamp else (w - 5 * len(text)) // 2 + 1), y + (h - 5) // 2, text, INK if lamp or not lit else RED)
shufrep = Picture(92, 85)
for i in range(4):
    words(shufrep, 28, 15 * i, 47, 15, "SHUFFLE", i % 2, i > 1)
    words(shufrep, 0, 15 * i, 28, 15, "REP", i % 2, i > 1)
for down in 0, 1:
    for lit in 0, 1:
        words(shufrep, 46 * down, 61 + 12 * lit, 23, 12, "EVEN", down, lit, False)
        words(shufrep, 23 + 46 * down, 61 + 12 * lit, 23, 12, "PL", down, lit, False)

monoster = Picture(56, 24, CASE)
for lit in 0, 1:
    write(monoster, 0, 3 + 12 * (1 - lit), "STEREO", RED if lit else DARK)
    write(monoster, 32, 3 + 12 * (1 - lit), "MONO", RED if lit else DARK)

text = Picture(155, 18, SCREEN)
for down, row in enumerate(LETTERS):
    for letter, code in row.items():
        across = {0: "ABCDEFGHIJKLMNOPQRSTUVWXYZ\"@", 1: "0123456789….:()-'!_+\\/[]^&%,=$#", 2: "ÅÖÄ?*"}[down].index(letter)
        text.draw(5 * across, 6 * down, shape(code))

# The digits: which of the seven strokes each has. Top, upper left, upper right, middle, lower left, lower right, bottom.
numbers = Picture(108, 13, SCREEN)
for digit, strokes in enumerate("1110111 0010010 1011101 1011011 0111010 1101011 1101111 1010010 1111111 1111011".split() + ["0000000", "0001000"]):
    for stroke, (x, y, w, h) in zip(strokes, [(1, 0, 6, 2), (0, 1, 2, 5), (6, 1, 2, 5), (1, 5, 6, 2), (0, 7, 2, 5), (6, 7, 2, 5), (1, 11, 6, 2)]):
        if stroke == "1": numbers.fill(9 * digit + x, y, w, h, INK)

playpaus = Picture(48, 9, SCREEN)
for i, name in enumerate(("play", "pause", "stop")): playpaus.draw(9 * i + 2, 2, SIGNS[name])

posbar = Picture(307, 10)
posbar.sunken(0, 2, 248, 6, DARK)
posbar.key(248, 0, 29, 10, False, RED)
posbar.key(278, 0, 29, 10, True, RED)

volume = Picture(68, 433)
for step in range(28):
    volume.sunken(0, 15 * step + 3, 68, 7, DARK)
    volume.fill(1, 15 * step + 4, 66 * step // 27, 5, RED)
volume.key(0, 422, 14, 11, True)
volume.key(15, 422, 14, 11)
balance = Picture(68, 433)
for step in range(28): balance.sunken(9, 15 * step + 3, 38, 7, DARK)
balance.key(0, 422, 14, 11, True)
balance.key(15, 422, 14, 11)

pledit = Picture(280, 186)
for y in 0, 21:
    for x in 0, 127, 153:
        for line in 7, 10: pledit.fill(x + (6 if x == 0 else 0), y + line, 19 if x == 0 else 25 if x == 127 else 2, 1, DARK)
    write(pledit, 26 + 20, y + 7, "SONG LIST")
    pledit.fill(12, y + 19, 13, 1, INK)
    for x, w in (26, 100), (127, 25), (153, 5): pledit.fill(x, y + 19, w, 1, INK)
    for x, name in (157, "shade"), (167, "close"):
        pledit.fill(x, y + 3, 9, 9, INK)
        pledit.fill(x + 1, y + 4, 7, 7, KEY)
        pledit.draw(x + 2, y + 5, SMALL[name])
pledit.fill(11, 42, 1, 29, INK)
pledit.fill(31, 42, 1, 29, INK)
pledit.sunken(35, 42, 10, 29, DARK)
for y in 42, 70: pledit.fill(36, y, 8, 1, DARK)
pledit.key(52, 53, 8, 18)
pledit.key(61, 53, 8, 18, True)
pledit.fill(12, 72, 113, 1, INK)
pledit.fill(126, 72, 131, 1, INK)
for i, name in enumerate(("ADD", "REM", "SEL", "MSC")): words(pledit, 11 + 29 * i, 80, 25, 18, name, lamp=False)
pledit.sunken(130, 80, 94, 11, SCREEN)
pledit.sunken(190, 92, 34, 12, SCREEN)
# The colon of the small clock.
for y in 96, 98: pledit.fill(210, y, 1, 1, INK)
for i, name in enumerate(SIGNS): pledit.draw(130 + 10 * i, 96, SIGNS[name])
words(pledit, 229, 80, 25, 18, "LST", lamp=False)
# What makes the list wider, and the list as only a bar: its left end, its middle and its right end.
pledit.fill(179, 0, 25, 38, CASE)
pledit.fill(179, 0, 25, 1, INK)
for x, y, w in (72, 42, 25), (72, 57, 25), (99, 42, 50), (99, 57, 50): pledit.fill(x, y, w, 14, CASE)
for x, y, w in (75, 42, 22), (72, 57, 25), (99, 42, 26), (99, 57, 26): pledit.fill(x, y + 2, w, 10, SCREEN)
for y in 42, 57:
    for x, name in (128, "whole"), (138, "close"):
        pledit.fill(x, y + 3, 9, 9, INK)
        pledit.fill(x + 1, y + 4, 7, 7, KEY)
        pledit.draw(x + 2, y + 5, SMALL[name])
for x, name in (52, "close"), (62, "shade"), (150, "whole"):
    pledit.fill(x, 42, 9, 9, INK)
    pledit.fill(x + 1, 43, 7, 7, LIGHT)
    pledit.draw(x + 2, 44, SMALL[name])
# The keys that ADD, REM, SEL, MSC and LST open, up and while the mouse is on them, and the bars beside them.
STACKS = {0: "URL DIR FILE", 54: "ALL CROP FILE MISC", 104: "INV NONE ALL", 154: "SORT INFO OPTS", 204: "NEW SAVE LOAD"}
for x, names in STACKS.items():
    for i, name in enumerate(names.split()):
        for across, down in (0, False), (23, True):
            pledit.key(x + across, 111 + 19 * i, 22, 18, down)
            write(pledit, x + across + (23 - 5 * len(name)) // 2, 111 + 19 * i + 7, name)
for x in 48, 100, 150, 200, 250: pledit.fill(x, 111, 3, 72, INK)

def bmp(picture):
    w, h = len(picture.rows[0]), len(picture.rows)
    body = b"".join((line := b"".join(bytes(color[::-1]) for color in row)) + bytes(-len(line) % 4) for row in reversed(picture.rows))
    return b"BM" + struct.pack("<IHHIIiiHHIIiiII", 54 + len(body), 0, 0, 54, 40, w, h, 1, 24, 0, len(body), 0, 0, 0, 0) + body

pictures = dict(main=main, titlebar=titlebar, cbuttons=cbuttons, shufrep=shufrep, monoster=monoster, text=text, nums_ex=numbers,
                playpaus=playpaus, posbar=posbar, volume=volume, balance=balance, pledit=pledit)
spectrum = [SCREEN, (155, 168, 129)] + [(29 + 6 * i, 40 + 5 * i, 24 + 5 * i) for i in range(16)][::-1] + [INK] * 6
with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED) as skin:
    # A fixed date, so that the same drawing gives the same file.
    def add(name, data): skin.writestr(zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0)), data, zipfile.ZIP_DEFLATED)
    for name, picture in pictures.items(): add(name + ".bmp", bmp(picture))
    add("pledit.txt", "[Text]\r\nNormal=#ECDCB6\r\nCurrent=#D9A55B\r\nNormalBG=#271F17\r\nSelectedBG=#6D2614\r\n")
    add("viscolor.txt", "".join("%d,%d,%d\r\n" % color for color in spectrum))
