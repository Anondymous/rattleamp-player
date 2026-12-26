/* Finds files in a zip that is in memory, and unpacks them. Part of decoder.c, for the skins.
 * Every place and size in a zip could be a lie, so each is checked against what there is. */

#include "../vendor/puff/puff.c"

/* The same as in most zip readers: more entries than this are left out. */
#define MOST_ENTRIES 1000
#define MOST_UNPACKED (2 * 1024 * 1024)

/* `list` is where the list of entries starts, and `before` how much was put in front of the zip. */
struct zip { const uint8_t *bytes; size_t size, list, before; int entries; };
/* A file in the zip, still packed. `bytes` is NULL if there is none. */
struct packed { const uint8_t *bytes; size_t size; int deflated, depth; };

static uint32_t two(const uint8_t *at) { return at[0] | (uint32_t)at[1] << 8; }
static uint32_t four(const uint8_t *at) { return two(at) | two(at + 2) << 16; }

/* Whether this many bytes from here on are inside. */
static int inside(const struct zip *zip, size_t at, size_t count) {
    return at <= zip->size && count <= zip->size - at;
}

/* A zip ends with its list of entries, then how long that is, and then maybe a comment. */
static int open_zip(struct zip *zip, const uint8_t *bytes, size_t size) {
    *zip = (struct zip){.bytes = bytes, .size = size};
    for (size_t back = 22; back <= size && back <= 22 + 65535; back++) {
        const uint8_t *end = bytes + size - back;
        if (four(end) != 0x06054b50) continue;
        size_t list_size = four(end + 12);
        if (list_size > size - back) continue;
        zip->list = size - back - list_size;
        if (four(bytes + zip->list) != 0x02014b50) continue; /* This is in the comment. */
        size_t stated = four(end + 16);
        zip->before = stated < zip->list ? zip->list - stated : 0;
        zip->entries = (int)two(end + 10);
        if (zip->entries > MOST_ENTRIES) zip->entries = MOST_ENTRIES;
        return 1;
    }
    return 0;
}

static uint8_t lower(uint8_t letter) { return letter >= 'A' && letter <= 'Z' ? letter + 32 : letter; }

/* How deep in folders this name is, or -1 if the file in it isn't called `wanted`. */
static int depth_of(const uint8_t *name, size_t length, const char *wanted) {
    size_t start = 0;
    int depth = 0;
    for (size_t i = 0; i < length; i++) {
        if (name[i] == '/' || name[i] == '\\') {
            start = i + 1;
            depth++;
        }
    }
    if (length - start != strlen(wanted)) return -1;
    for (size_t i = start; i < length; i++) {
        if (lower(name[i]) != (uint8_t)wanted[i - start]) return -1;
    }
    return depth;
}

/* Where an entry's own bytes are. The list says how many, and the entry's own header where. */
static struct packed entry_at(const struct zip *zip, const uint8_t *listed) {
    struct packed none = {0}, found = {.size = four(listed + 20), .deflated = two(listed + 10) == 8};
    if (two(listed + 8) & 1) return none; /* It needs a password. */
    if (!found.deflated && two(listed + 10) != 0) return none;
    size_t header = zip->before + four(listed + 42);
    if (!inside(zip, header, 30) || four(zip->bytes + header) != 0x04034b50) return none;
    size_t start = header + 30 + two(zip->bytes + header + 26) + two(zip->bytes + header + 28);
    if (!inside(zip, start, found.size)) return none;
    found.bytes = zip->bytes + start;
    return found;
}

/* Finds a file by its name in small letters, in any folder. The least deep one counts, and the last
 * of those, as if they had all been unpacked over each other. */
static struct packed find(const struct zip *zip, const char *wanted) {
    struct packed best = {0};
    size_t at = zip->list;
    for (int i = 0; i < zip->entries && inside(zip, at, 46); i++) {
        const uint8_t *listed = zip->bytes + at;
        size_t name = two(listed + 28);
        if (four(listed) != 0x02014b50 || !inside(zip, at + 46, name)) break;
        int depth = depth_of(listed + 46, name, wanted);
        if (depth >= 0 && (best.bytes == NULL || depth <= best.depth)) {
            struct packed found = entry_at(zip, listed);
            found.depth = depth;
            if (found.bytes != NULL) best = found;
        }
        at += 46 + name + two(listed + 30) + two(listed + 32);
    }
    return best;
}

/* Returns how many bytes it came to. 0 if there is no such file, or it is damaged or too big. */
static size_t unpack(struct packed file, uint8_t to[MOST_UNPACKED]) {
    if (file.bytes == NULL) return 0;
    if (!file.deflated) {
        if (file.size > MOST_UNPACKED) return 0;
        memcpy(to, file.bytes, file.size);
        return file.size;
    }
    unsigned long room = MOST_UNPACKED, size = file.size;
    /* After an error, `room` means nothing. */
    return puff(to, &room, file.bytes, &size) == 0 ? room : 0;
}
