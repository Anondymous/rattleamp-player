/* Reads a BMP picture that is in memory. Part of decoder.c, for the skins. */

#define LARGEST_SIDE 1024

/* Where a picture goes: 3 bytes a pixel (red, green, blue), in a bigger picture `stride` bytes wide.
 * What is outside of w times h is left out. */
struct slot { uint8_t *pixels; size_t stride; int w, h; };

static void put(const struct slot *slot, int x, int y, const uint8_t blue_green_red[3]) {
    if (x < 0 || y < 0 || x >= slot->w || y >= slot->h) return;
    uint8_t *to = slot->pixels + (size_t)y * slot->stride + (size_t)x * 3;
    to[0] = blue_green_red[2];
    to[1] = blue_green_red[1];
    to[2] = blue_green_red[0];
}

/* Packed 4-bit and 8-bit pictures: runs of one color, and rows from the bottom up. */
static void read_runs(const struct slot *slot, const uint8_t *at, const uint8_t *end, int bits, int w, int h, const uint8_t (*colors)[4]) {
    int x = 0, y = h - 1;
    while (end - at >= 2 && y >= 0) {
        int count = at[0], value = at[1];
        at += 2;
        if (count > 0) {
            for (int i = 0; i < count && x < w; i++, x++) {
                int color = bits == 8 ? value : i % 2 ? value & 15 : value >> 4;
                put(slot, x, y, colors[color]);
            }
        } else if (value == 0) { /* The end of the row. */
            x = 0;
            y--;
        } else if (value == 1) { /* The end of the picture. */
            return;
        } else if (value == 2) { /* A jump. */
            if (end - at < 2) return;
            x += at[0];
            y -= at[1];
            at += 2;
            if (x > w) x = w;
        } else { /* This many single pixels, in an even number of bytes. */
            int bytes = bits == 8 ? value : (value + 1) / 2;
            if (end - at < bytes) return;
            for (int i = 0; i < value && x < w; i++, x++) {
                int color = bits == 8 ? at[i] : i % 2 ? at[i / 2] & 15 : at[i / 2] >> 4;
                put(slot, x, y, colors[color]);
            }
            at += bytes + (bytes & 1);
            if (at > end) return;
        }
    }
}

/* Puts the picture in the slot. `w` and `h` get how much of the slot it fills. Returns 0 if it can't
 * be read. A picture that was cut off keeps the rows that are there. */
static int read_bmp(const uint8_t *file, size_t size, const struct slot *slot, int *filled_w, int *filled_h) {
    if (size < 26 || file[0] != 'B' || file[1] != 'M') return 0;
    size_t pixels = four(file + 10), header = four(file + 14);
    int old = header == 12;
    if (!old && header < 40) return 0;
    if (header > size - 14 || pixels > size) return 0;
    uint32_t wide = old ? two(file + 18) : four(file + 18), high = old ? two(file + 20) : four(file + 22);
    int bits = (int)two(file + (old ? 24 : 28)), top_down = 0;
    uint32_t packing = old ? 0 : four(file + 30);
    if (!old && high & 0x80000000) {
        high = -high; /* Less than zero means that the top row comes first. */
        top_down = 1;
    }
    if (wide == 0 || wide > LARGEST_SIDE || high == 0 || high > LARGEST_SIDE) return 0;
    int w = (int)wide, h = (int)high;

    /* The colors that the pixels are numbers of. Any that are missing are black. */
    static uint8_t colors[256][4];
    memset(colors, 0, sizeof colors);
    if (bits <= 8) {
        size_t each = old ? 3 : 4, at = 14 + header, count = old ? 0 : four(file + 46);
        if (packing == 3) return 0;
        if (count == 0 || count > 256) count = (size_t)1 << bits;
        for (size_t i = 0; i < count && i < 256 && at + each <= size; i++, at += each) memcpy(colors[i], file + at, 3);
    }

    /* 16 bits are 5 for each color, or 6 for green if the file says so. */
    int six_green = 0;
    if (packing == 3) {
        if (size < 14 + 52) return 0;
        uint32_t red = four(file + 54), green = four(file + 58), blue = four(file + 62);
        if (bits == 16 && red == 0xF800 && green == 0x7E0 && blue == 0x1F) six_green = 1;
        else if (bits == 16 && red == 0x7C00 && green == 0x3E0 && blue == 0x1F) six_green = 0;
        else if (bits != 32 || red != 0xFF0000 || green != 0xFF00 || blue != 0xFF) return 0;
    } else if ((packing == 1 && bits == 8) || (packing == 2 && bits == 4)) {
        if (top_down) return 0;
        read_runs(slot, file + pixels, file + size, bits, w, h, (const uint8_t (*)[4])colors);
    } else if (packing != 0) {
        return 0;
    }
    if (bits != 1 && bits != 4 && bits != 8 && bits != 16 && bits != 24 && bits != 32) return 0;

    size_t row_size = ((size_t)w * (size_t)bits + 31) / 32 * 4;
    for (int row = 0; packing != 1 && packing != 2 && row < h; row++) {
        size_t start = pixels + (size_t)row * row_size;
        /* The last row may lack the bytes that fill it up to a multiple of 4. */
        if (start + ((size_t)w * (size_t)bits + 7) / 8 > size) break;
        const uint8_t *from = file + start;
        for (int x = 0; x < w; x++) {
            const uint8_t *color;
            uint8_t mixed[3];
            if (bits <= 8) {
                int shift = 8 - bits - x * bits % 8;
                color = colors[from[x * bits / 8] >> shift & ((1 << bits) - 1)];
            } else if (bits == 16) {
                uint32_t pixel = two(from + x * 2);
                uint32_t blue = pixel & 31, green = six_green ? pixel >> 5 & 63 : pixel >> 5 & 31;
                uint32_t red = six_green ? pixel >> 11 : pixel >> 10 & 31;
                mixed[0] = (uint8_t)(blue * 255 / 31);
                mixed[1] = (uint8_t)(green * 255 / (six_green ? 63 : 31));
                mixed[2] = (uint8_t)(red * 255 / 31);
                color = mixed;
            } else {
                color = from + x * bits / 8;
            }
            put(slot, x, top_down ? row : h - 1 - row, color);
        }
    }
    *filled_w = w < slot->w ? w : slot->w;
    *filled_h = h < slot->h ? h : slot->h;
    return 1;
}
