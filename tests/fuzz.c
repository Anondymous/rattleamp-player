/* Runs the decoder on bytes in memory, for finding inputs that break it.
 * With REPLAY it runs once on each file named. Without, clang's fuzzer calls it (see fuzz.sh). */
#include "../decoder/decoder.c"

#include <setjmp.h>
#include <stdio.h>
#include <stdlib.h>

static const uint8_t *next;
static size_t left;
static jmp_buf done;

static void leave(int code) { longjmp(done, code + 1); }

static size_t read_some(uint8_t *to, size_t room) {
    size_t count = left < room ? left : room;
    if (count > 4096) count = 4096;
    memcpy(to, next, count);
    next += count;
    left -= count;
    return count;
}

/* Reads every byte, so that the checks notice any that was never set. */
static void write_all(const void *data, size_t size) {
    volatile uint8_t sum = 0;
    for (size_t i = 0; i < size; i++) sum += ((const uint8_t *)data)[i];
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    for (int job = 0; job < JOBS; job++) {
        next = data;
        left = size;
        if (setjmp(done) == 0) do_job((enum job)job);
    }
    /* Straight from this memory, which ends where the file does, so that reading past it is noticed. */
    struct slot slot = {skin.sheet, SHEET_WIDTH * 3, 275, 116};
    int w, h;
    read_bmp(data, size, &slot, &w, &h);
    struct zip zip;
    if (open_zip(&zip, data, size)) unpack(find(&zip, "main.bmp"), unpacked);
    return 0;
}

#ifdef REPLAY
int main(int count, char **names) {
    for (int i = 1; i < count; i++) {
        FILE *file = fopen(names[i], "rb");
        if (!file) return 1;
        fseek(file, 0, SEEK_END);
        size_t size = (size_t)ftell(file);
        rewind(file);
        uint8_t *data = malloc(size + 1);
        if (!data || fread(data, 1, size, file) != size) return 1;
        fclose(file);
        LLVMFuzzerTestOneInput(data, size);
        free(data);
    }
    return 0;
}
#endif
