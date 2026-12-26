/* For CBMC: wire_next with any bytes at all, of any length up to twice the largest message.
 * The bytes are in a block of exactly `have` bytes, so that reading one byte too many is caught. */
#include "wire.h"

#include <assert.h>
#include <stdlib.h>
#include <string.h>

size_t nondet_size(void);

static bool same(struct wire_message a, struct wire_message b) {
    return a.kind == b.kind && a.size == b.size && a.jump == b.jump && a.rate == b.rate
        && a.sound_size == b.sound_size && a.paused == b.paused && a.left == b.left && a.right == b.right;
}

/* A report stays within its 28 bytes, and the player's side of it is tested against this one. */
static void report(void) {
    struct wire_report report; /* Not set: any numbers. */
    uint8_t *out = malloc(WIRE_REPORT_SIZE);
    __CPROVER_assume(out != NULL);
    wire_report(out, &report);
    assert(out[0] == 'R' && out[1] == 'A' && out[2] == 'r' && out[3] == 'p');
    uint64_t heard = 0;
    for (int i = 0; i < 8; i++) heard |= (uint64_t)out[8 + i] << (8 * i);
    assert(heard == report.heard);
}

int main(void) {
    report();
    size_t all = nondet_size(), have = nondet_size();
    __CPROVER_assume(have <= all && all <= 2 * WIRE_LARGEST);
    uint8_t *bytes = malloc(all); /* CBMC fills it with any bytes. */
    __CPROVER_assume(bytes != NULL);
    uint8_t *start = malloc(have);
    __CPROVER_assume(start != NULL);
    memcpy(start, bytes, have);

    struct wire_message message = wire_next(start, have);
    switch (message.kind) {
    case WIRE_MORE:
        /* It only waits for a message that can be valid and that the inbox has room for. */
        assert(message.size == 0 && have < WIRE_LARGEST);
        break;
    case WIRE_BAD:
        assert(message.size == 0);
        break;
    case WIRE_START:
        assert(message.size == WIRE_HEADER + 8 && message.rate >= WIRE_LOWEST_RATE && message.rate <= WIRE_HIGHEST_RATE);
        break;
    case WIRE_SOUND:
        assert(message.sound_size >= WIRE_FRAME && message.sound_size <= WIRE_MOST_SOUND);
        assert(message.sound_size % WIRE_FRAME == 0 && message.size == WIRE_HEADER + message.sound_size);
        break;
    case WIRE_PAUSE:
        assert(message.size == WIRE_HEADER + 1 && start[WIRE_HEADER] <= 1 && message.paused == (start[WIRE_HEADER] == 1));
        break;
    case WIRE_VOLUME:
        assert(message.size == WIRE_HEADER + 4 && message.left <= WIRE_FULL_VOLUME && message.right <= WIRE_FULL_VOLUME);
        break;
    default:
        assert(0);
    }
    /* A whole message is inside what arrived, and always moves on. */
    if (message.kind != WIRE_MORE && message.kind != WIRE_BAD) assert(message.size >= WIRE_HEADER && message.size <= have);

    /* How the bytes were cut up on their way makes no difference: with more of the same bytes there, a
     * message or a refusal stays exactly what it was. */
    struct wire_message later = wire_next(bytes, all);
    if (message.kind != WIRE_MORE) assert(same(message, later));
    return 0;
}
