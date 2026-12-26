#include "wire.h"

#include <string.h>

_Static_assert(INBOX_SIZE >= WIRE_LARGEST, "The inbox must hold the largest message.");

static uint16_t u16(const uint8_t *at) {
    return (uint16_t)(at[0] | at[1] << 8);
}

static uint32_t u32(const uint8_t *at) {
    return (uint32_t)at[0] | (uint32_t)at[1] << 8 | (uint32_t)at[2] << 16 | (uint32_t)at[3] << 24;
}

static void put32(uint8_t *at, uint32_t value) {
    for (int i = 0; i < 4; i++) at[i] = (uint8_t)(value >> (8 * i) & 0xff);
}

bool wire_greeted(const uint8_t *bytes) {
    return memcmp(bytes, WIRE_GREETING, WIRE_GREETING_SIZE) == 0;
}

struct wire_message wire_next(const uint8_t *bytes, size_t have) {
    struct wire_message more = {.kind = WIRE_MORE}, bad = {.kind = WIRE_BAD}, message = {0};
    if (have < WIRE_HEADER) return more;
    size_t length = u16(bytes + 2);
    /* The header is judged before any more is waited for, so that nonsense is refused at once. */
    bool fits;
    switch (bytes[0]) {
    case WIRE_START: fits = length == 8; break;
    case WIRE_SOUND: fits = length >= WIRE_FRAME && length <= WIRE_MOST_SOUND && length % WIRE_FRAME == 0; break;
    case WIRE_PAUSE: fits = length == 1; break;
    case WIRE_VOLUME: fits = length == 4; break;
    default: fits = false;
    }
    if (!fits || bytes[1] != 0) return bad;
    if (have < WIRE_HEADER + length) return more;

    const uint8_t *body = bytes + WIRE_HEADER;
    message.kind = (enum wire_kind)bytes[0];
    message.size = WIRE_HEADER + length;
    switch (message.kind) {
    case WIRE_START:
        message.jump = u32(body);
        message.rate = u32(body + 4);
        if (message.rate < WIRE_LOWEST_RATE || message.rate > WIRE_HIGHEST_RATE) return bad;
        break;
    case WIRE_SOUND:
        message.sound_size = length;
        break;
    case WIRE_PAUSE:
        if (body[0] > 1) return bad;
        message.paused = body[0] == 1;
        break;
    default:
        message.left = u16(body);
        message.right = u16(body + 2);
        if (message.left > WIRE_FULL_VOLUME || message.right > WIRE_FULL_VOLUME) return bad;
    }
    return message;
}

void wire_report(uint8_t out[WIRE_REPORT_SIZE], const struct wire_report *report) {
    put32(out, WIRE_REPORT_MARK);
    put32(out + 4, report->jump);
    put32(out + 8, (uint32_t)(report->heard & 0xffffffff));
    put32(out + 12, (uint32_t)(report->heard >> 32));
    put32(out + 16, report->gaps);
    put32(out + 20, report->trouble);
    put32(out + 24, report->detail);
}

void inbox_used(struct inbox *inbox, size_t size) {
    if (size > inbox->have) size = inbox->have;
    memmove(inbox->bytes, inbox->bytes + size, inbox->have - size);
    inbox->have -= size;
}
