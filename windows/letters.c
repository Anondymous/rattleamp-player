#include "letters.h"

static void put_sound(const struct host *host, struct ring *ring, const uint8_t *sound, size_t size) {
    while (size > 0) {
        size_t put = ring_put(ring, sound, size);
        sound += put, size -= put;
        host->news();
        /* Only a player that sends more than it may ever waits here. */
        if (put == 0) host->wait_for_room();
    }
}

static void take_in(const struct host *host, struct ring *ring, struct asked *asked, const struct wire_message *message) {
    host->lock();
    switch (message->kind) {
    case WIRE_START:
        asked->starts++, asked->jump = message->jump, asked->rate = message->rate;
        asked->point = ring_end(ring);
        break;
    case WIRE_PAUSE:
        asked->paused = message->paused;
        break;
    case WIRE_VOLUME:
        asked->left = message->left, asked->right = message->right;
        break;
    default:
        break;
    }
    host->unlock();
    host->news();
}

enum ending letters_read(const struct host *host, struct ring *ring, struct asked *asked) {
    static struct inbox inbox;
    bool greeted = false;
    for (;;) {
        size_t room = INBOX_SIZE - inbox.have, count = host->read(inbox.bytes + inbox.have, room);
        if (count == 0 || count > room) return greeted ? PLAYER_ENDED : NEVER_BEGAN;
        inbox.have += count;
        if (!greeted) {
            if (inbox.have < WIRE_GREETING_SIZE) continue;
            if (!wire_greeted(inbox.bytes)) return NEVER_BEGAN;
            inbox_used(&inbox, WIRE_GREETING_SIZE);
            greeted = true;
        }
        for (;;) {
            struct wire_message message = wire_next(inbox.bytes, inbox.have);
            if (message.kind == WIRE_MORE) break;
            /* Never guess where the next message starts. */
            if (message.kind == WIRE_BAD) return NOT_A_MESSAGE;
            if (message.kind == WIRE_SOUND) put_sound(host, ring, inbox.bytes + WIRE_HEADER, message.sound_size);
            else take_in(host, ring, asked, &message);
            inbox_used(&inbox, message.size);
        }
    }
}
