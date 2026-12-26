/* The "skin" job: reads a classic Winamp skin, which is a zip of BMP pictures and two text files with
 * colors. Part of decoder.c.
 *
 * It writes one message, always of the same size:
 *   "RSK1"
 *   for each of the 12 pictures below: how wide and high it is, as 16-bit numbers, or zeros if it is missing
 *   1 if the digits come from nums_ex.bmp, or 0. Then three zeros
 *   28 colors, each as 1 if it was found or else 0, and then red, green, blue: 4 for the list and 24
 *   for the spectrum
 *   the sheet: one picture with all of them, each at its own place, 3 bytes a pixel
 * src/skin.rt reads it, and has the same places. */

#include "zip.c"
#include "bmp.c"

#define LARGEST_SKIN (8 * 1024 * 1024)
#define SHEET_WIDTH 640
#define SHEET_HEIGHT 512
#define PICTURES 12
#define DIGITS 5
#define LIST_COLORS 4
#define SPECTRUM_COLORS 24

/* The first file that can be read is used. */
static const struct { const char *names[2]; int x, y, w, h; } pictures[PICTURES] = {
    {{"titlebar.bmp"}, 0, 0, 344, 87},
    {{"main.bmp"}, 0, 87, 275, 116},
    {{"pledit.bmp"}, 0, 203, 280, 186},
    {{"posbar.bmp"}, 0, 389, 307, 10},
    {{"text.bmp"}, 0, 399, 155, 74},
    {{"nums_ex.bmp", "numbers.bmp"}, 160, 399, 108, 13},
    {{"playpaus.bmp"}, 160, 412, 48, 9},
    {{"monoster.bmp"}, 160, 421, 56, 24},
    {{"cbuttons.bmp"}, 160, 445, 136, 36},
    {{"volume.bmp"}, 344, 0, 68, 433},
    {{"balance.bmp", "volume.bmp"}, 412, 0, 68, 433},
    {{"shufrep.bmp"}, 480, 0, 92, 85},
};

struct color { uint8_t found, rgb[3]; };

static struct {
    char mark[4];
    uint16_t sizes[PICTURES][2];
    uint8_t digits_are_ex, zeros[3];
    struct color list[LIST_COLORS], spectrum[SPECTRUM_COLORS];
    uint8_t sheet[SHEET_WIDTH * SHEET_HEIGHT * 3];
} skin;
_Static_assert(sizeof skin == 168 + SHEET_WIDTH * SHEET_HEIGHT * 3, "the message has no gaps");

static uint8_t zipped[LARGEST_SKIN], unpacked[MOST_UNPACKED];

/* Text is read a line at a time, from `at` up to `end`. */
struct text { const uint8_t *at, *end; };

static int next_line(struct text *rest, struct text *line) {
    if (rest->at == rest->end) return 0;
    line->at = rest->at;
    while (rest->at < rest->end && *rest->at != '\n' && *rest->at != '\r') rest->at++;
    line->end = rest->at;
    if (rest->at < rest->end) rest->at++;
    return 1;
}

static void skip_spaces(struct text *line) {
    while (line->at < line->end && (*line->at == ' ' || *line->at == '\t')) line->at++;
}

/* Takes this word in small letters, if the line goes on with it. */
static int take(struct text *line, const char *word) {
    size_t length = strlen(word);
    if ((size_t)(line->end - line->at) < length) return 0;
    for (size_t i = 0; i < length; i++) {
        if (lower(line->at[i]) != (uint8_t)word[i]) return 0;
    }
    line->at += length;
    return 1;
}

static int hex_digit(uint8_t letter) {
    letter = lower(letter);
    return letter >= '0' && letter <= '9' ? letter - '0' : letter >= 'a' && letter <= 'f' ? letter - 'a' + 10 : -1;
}

/* pledit.txt has lines such as "Normal=#00FF00". */
static void read_list_colors(struct text rest) {
    static const char *const names[LIST_COLORS] = {"normal", "current", "normalbg", "selectedbg"};
    struct text line;
    while (next_line(&rest, &line)) {
        for (int i = 0; i < LIST_COLORS; i++) {
            struct text value = line;
            skip_spaces(&value);
            if (!take(&value, names[i])) continue;
            skip_spaces(&value);
            if (!take(&value, "=")) continue;
            skip_spaces(&value);
            take(&value, "#");
            struct color color = {.found = 1};
            for (int digit = 0; digit < 6; digit++) {
                int number = value.at < value.end ? hex_digit(*value.at++) : -1;
                if (number < 0) color.found = 0;
                else color.rgb[digit / 2] = (uint8_t)(color.rgb[digit / 2] * 16 + number);
            }
            if (color.found) skin.list[i] = color;
        }
    }
}

/* viscolor.txt has a line such as "24,33,41, // color 0" for each color. Other lines are left out. */
static void read_spectrum_colors(struct text rest) {
    struct text line;
    int i = 0;
    while (i < SPECTRUM_COLORS && next_line(&rest, &line)) {
        struct color color = {.found = 1};
        for (int part = 0; part < 3; part++) {
            while (part > 0 && line.at < line.end && (*line.at == ',' || *line.at == ' ' || *line.at == '\t')) line.at++;
            skip_spaces(&line);
            int digits = 0, number = 0;
            for (; line.at < line.end && *line.at >= '0' && *line.at <= '9'; line.at++, digits++) {
                if (number < 256) number = number * 10 + *line.at - '0';
            }
            if (digits == 0) color.found = 0;
            color.rgb[part] = (uint8_t)(number < 256 ? number : 255);
        }
        if (color.found) skin.spectrum[i++] = color;
    }
}

static struct text unpack_text(const struct zip *zip, const char *name) {
    size_t size = unpack(find(zip, name), unpacked);
    return (struct text){unpacked, unpacked + size};
}

static void read_skin(void) {
    size_t size = 0;
    for (;;) {
        size_t count = read_some(zipped + size, sizeof zipped - size);
        if (count == 0) break;
        size += count;
    }
    struct zip zip;
    /* A full buffer means that there may be more. */
    if (size == sizeof zipped || !open_zip(&zip, zipped, size)) leave(NOTHING_FOUND);

    memset(&skin, 0, sizeof skin);
    memcpy(skin.mark, "RSK1", sizeof skin.mark);
    int found = 0;
    for (int i = 0; i < PICTURES; i++) {
        size_t place = (size_t)(pictures[i].y * SHEET_WIDTH + pictures[i].x) * 3;
        struct slot slot = {skin.sheet + place, SHEET_WIDTH * 3, pictures[i].w, pictures[i].h};
        for (int which = 0; which < 2 && pictures[i].names[which] != NULL && skin.sizes[i][0] == 0; which++) {
            size_t bytes = unpack(find(&zip, pictures[i].names[which]), unpacked);
            int w, h;
            if (!read_bmp(unpacked, bytes, &slot, &w, &h)) continue;
            skin.sizes[i][0] = (uint16_t)w;
            skin.sizes[i][1] = (uint16_t)h;
            if (i == DIGITS) skin.digits_are_ex = which == 0;
            found++;
        }
    }
    if (found == 0) leave(NOTHING_FOUND);
    read_list_colors(unpack_text(&zip, "pledit.txt"));
    read_spectrum_colors(unpack_text(&zip, "viscolor.txt"));
    write_all(&skin, sizeof skin);
    leave(FINISHED);
}
