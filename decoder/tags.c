/* The "tags" and "info" jobs: find the title and the artist in an MP3's tag, and for "info" also the
 * album and the year. Part of decoder.c.
 *
 * It looks at an ID3v2 tag (versions 2.2 to 2.4), or an ID3v1 tag, if one starts where the file is
 * positioned. It always writes 512 bytes, or 1024 for "info": each field as up to 255 bytes of
 * UTF-8 followed by zeros. What it can't find stays empty. */

#define FIELD_SIZE 256
#define NAME_SIZE 30
/* Reading stops here, however long the tag says it is. Cover art can come before the title. */
#define MOST_OF_A_TAG (16 * 1024 * 1024)

static struct {
    size_t have, at;    /* What is in `input`, and how much of that has been used. */
    uint32_t tag_left;  /* Bytes of the tag, as they are in the file. */
    uint32_t part_left; /* Bytes of the frame or header that is being read. */
    int unsync;         /* Whether a zero was put after each byte 255, which must be taken out. */
    int count_zeros;    /* Whether part_left counts those zeros. It does in version 2.4. */
    int after_255;
} tag;

/* The next byte as it is in the file, or -1 at the end. */
static int file_byte(void) {
    if (tag.tag_left == 0) return -1;
    if (tag.at == tag.have) {
        tag.at = 0;
        tag.have = read_some(input, INPUT_SIZE);
        if (tag.have == 0) return -1;
    }
    tag.tag_left--;
    return input[tag.at++];
}

/* The next byte of the current part, or -1 at its end. */
static int part_byte(void) {
    if (tag.part_left == 0) return -1;
    int byte = file_byte();
    if (byte == 0 && tag.unsync && tag.after_255) {
        if (tag.count_zeros && --tag.part_left == 0) return -1;
        byte = file_byte();
    }
    if (byte < 0) return -1;
    tag.part_left--;
    tag.after_255 = byte == 255;
    return byte;
}

static int read_part(uint8_t *to, uint32_t size) {
    tag.part_left = size;
    for (uint32_t i = 0; i < size; i++) {
        int byte = part_byte();
        if (byte < 0) return 0;
        to[i] = (uint8_t)byte;
    }
    return 1;
}

static uint32_t big_endian(const uint8_t *bytes, int count) {
    uint32_t value = 0;
    for (int i = 0; i < count; i++) value = value << 8 | bytes[i];
    return value;
}

/* Four bytes of 7 bits each. Some programs write plain numbers there, which shows if a top bit is set. */
static uint32_t seven_bit(const uint8_t *bytes) {
    if ((bytes[0] | bytes[1] | bytes[2] | bytes[3]) & 0x80) return big_endian(bytes, 4);
    return (uint32_t)bytes[0] << 21 | (uint32_t)bytes[1] << 14 | (uint32_t)bytes[2] << 7 | bytes[3];
}

/* Adds a letter as UTF-8. Returns 0 if it doesn't fit, always leaving a zero at the end. */
static int put_letter(uint8_t field[FIELD_SIZE], size_t *used, uint32_t letter) {
    uint8_t bytes[4];
    size_t count;
    if (letter < 0x80) {
        bytes[0] = (uint8_t)letter;
        count = 1;
    } else if (letter < 0x800) {
        bytes[0] = (uint8_t)(0xC0 | letter >> 6);
        count = 2;
    } else if (letter < 0x10000) {
        bytes[0] = (uint8_t)(0xE0 | letter >> 12);
        count = 3;
    } else {
        bytes[0] = (uint8_t)(0xF0 | letter >> 18);
        count = 4;
    }
    for (size_t i = 1; i < count; i++) bytes[i] = (uint8_t)(0x80 | (letter >> 6 * (count - 1 - i) & 0x3F));
    if (*used + count >= FIELD_SIZE) return 0;
    memcpy(field + *used, bytes, count);
    *used += count;
    return 1;
}

/* Windows' Western letters. They are the same as Latin-1, but with signs such as curly quotes in 128 to
 * 159, where Latin-1 has nothing to show. Tags that claim to be Latin-1 often use them. */
static uint32_t western(uint8_t byte) {
    static const uint16_t signs[32] = {
        0x20AC, 0x20, 0x201A, 0x192, 0x201E, 0x2026, 0x2020, 0x2021, 0x2C6, 0x2030, 0x160, 0x2039, 0x152, 0x20, 0x17D, 0x20,
        0x20, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x2DC, 0x2122, 0x161, 0x203A, 0x153, 0x20, 0x17E, 0x178,
    };
    return byte >= 128 && byte < 160 ? signs[byte - 128] : byte;
}

/* The rest of the current part is text. Only the first of several values counts. */
static void read_text(uint8_t field[FIELD_SIZE]) {
    size_t used = 0;
    int encoding = part_byte();
    if (encoding == 0) {
        for (int byte; (byte = part_byte()) > 0;) {
            if (!put_letter(field, &used, western((uint8_t)byte))) return;
        }
    } else if (encoding == 1 || encoding == 2) {
        /* A mark at the start says the order of the bytes. Without one, 2 means the other order. */
        int little = encoding == 1;
        uint32_t high = 0;
        for (int first = 1;; first = 0) {
            int a = part_byte(), b = part_byte();
            if (a < 0 || b < 0) return;
            uint32_t unit = little ? (uint32_t)(b << 8 | a) : (uint32_t)(a << 8 | b);
            if (first && (unit == 0xFFFE || unit == 0xFEFF)) {
                if (unit == 0xFFFE) little = !little;
                continue;
            }
            if (unit == 0) return;
            if (unit >= 0xD800 && unit < 0xDC00) {
                high = unit;
                continue;
            }
            /* Two halves make one letter. Half a letter alone is left out. */
            if (unit >= 0xDC00 && unit < 0xE000) {
                if (high == 0) continue;
                unit = 0x10000 + ((high - 0xD800) << 10) + (unit - 0xDC00);
            }
            high = 0;
            if (!put_letter(field, &used, unit)) return;
        }
    } else if (encoding == 3) {
        for (int byte; (byte = part_byte()) > 0;) {
            if (used == FIELD_SIZE - 1) {
                /* Full. If that is in the middle of a letter, its beginning goes too. */
                if ((byte & 0xC0) == 0x80) {
                    while (used > 0 && (field[used - 1] & 0xC0) == 0x80) field[--used] = 0;
                    if (used > 0) field[--used] = 0;
                }
                return;
            }
            field[used++] = (uint8_t)byte;
        }
    }
}

static int is_frame_name(const uint8_t name[4]) {
    for (int i = 0; i < 4; i++) {
        if (!((name[i] >= 'A' && name[i] <= 'Z') || (name[i] >= '0' && name[i] <= '9'))) return 0;
    }
    return 1;
}

enum { TITLE, ARTIST, ALBUM, YEAR, FIELDS };

/* Which field a frame is, or FIELDS if none. */
static int field_of(const uint8_t *name, int version) {
    static const char *const old[FIELDS] = {"TT2", "TP1", "TAL", "TYE"}, *const new[FIELDS] = {"TIT2", "TPE1", "TALB", "TYER"};
    for (int i = 0; i < FIELDS; i++) {
        if (memcmp(name, version == 2 ? old[i] : new[i], version == 2 ? 3 : 4) == 0) return i;
    }
    return version == 4 && memcmp(name, "TDRC", 4) == 0 ? YEAR : FIELDS;
}

static int all_found(uint8_t fields[FIELDS][FIELD_SIZE], int wanted) {
    for (int i = 0; i < wanted; i++) {
        if (fields[i][0] == 0) return 0;
    }
    return 1;
}

/* Reads until it has the first `wanted` fields. */
static void read_id3v2(uint8_t fields[FIELDS][FIELD_SIZE], int wanted, const uint8_t header[10]) {
    int version = header[3], flags = header[5];
    if (version < 2 || version > 4) return;
    if (version == 2 && flags & 0x40) return; /* A compression that was never defined. */
    uint32_t size = seven_bit(header + 6);
    tag.tag_left = size < MOST_OF_A_TAG ? size : MOST_OF_A_TAG;
    tag.unsync = flags & 0x80 && version < 4;
    tag.count_zeros = version == 4;

    uint8_t bytes[10];
    if (version > 2 && flags & 0x40) {
        if (!read_part(bytes, 4)) return;
        uint32_t extended = version == 3 ? big_endian(bytes, 4) : seven_bit(bytes);
        if (version == 4) extended = extended < 4 ? 0 : extended - 4;
        tag.part_left = extended;
        while (part_byte() >= 0) {}
    }
    uint32_t rest = 0;
    while (!all_found(fields, wanted)) {
        int short_header = version == 2;
        tag.unsync = flags & 0x80 && version < 4;
        if (!read_part(bytes, short_header ? 6 : 10) || bytes[0] == 0) return;
        /* No frame starts here, so the size before this was a plain number after all. */
        if (rest > 10 && !is_frame_name(bytes)) {
            tag.part_left = rest - 10;
            rest = 0;
            while (part_byte() >= 0) {}
            continue;
        }
        int which = field_of(bytes, version);
        uint8_t *field = which < wanted ? fields[which] : NULL;

        int about = short_header ? 0 : bytes[9], extra = 0;
        if (version == 3) {
            if (about & 0xC0) field = NULL; /* Compressed or encrypted. */
            if (about & 0x20) extra = 1;
        } else if (version == 4) {
            if (about & 0x0C) field = NULL;
            if (about & 0x40) extra += 1;
            if (about & 0x01) extra += 4;
            tag.unsync = about & 0x02 || flags & 0x80;
        }
        /* Version 4 does this for each frame by itself, the older ones for the whole tag. */
        if (version == 4) tag.after_255 = 0;
        tag.part_left = short_header ? big_endian(bytes + 3, 3) : version == 3 ? big_endian(bytes + 4, 4) : seven_bit(bytes + 4);
        rest = version == 4 ? big_endian(bytes + 4, 4) - tag.part_left : 0;
        while (extra-- > 0) part_byte();
        if (field != NULL && field[0] == 0) read_text(field);
        while (part_byte() >= 0) {}
    }
}

static void read_tags(int wanted) {
    static uint8_t fields[FIELDS][FIELD_SIZE];
    /* The old kind of tag: "TAG", and then each field in a place of its own. */
    static const int sizes[FIELDS] = {NAME_SIZE, NAME_SIZE, NAME_SIZE, 4};
    uint8_t start[3 + 3 * NAME_SIZE + 4];
    memset(fields, 0, sizeof fields);
    memset(&tag, 0, sizeof tag);
    tag.tag_left = sizeof start;
    if (read_part(start, 10)) {
        if (memcmp(start, "ID3", 3) == 0) {
            read_id3v2(fields, wanted, start);
        } else if (memcmp(start, "TAG", 3) == 0 && read_part(start + 10, sizeof start - 10)) {
            for (int which = 0; which < wanted; which++) {
                const uint8_t *name = start + 3 + which * NAME_SIZE;
                size_t used = 0;
                for (int i = 0; i < sizes[which] && name[i] != 0; i++) put_letter(fields[which], &used, western(name[i]));
            }
        }
    }
    write_all(fields, (size_t)wanted * FIELD_SIZE);
    leave(FINISHED);
}
