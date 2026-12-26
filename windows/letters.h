/* Reads the player's messages as they arrive, puts the sound in the ring, and keeps what else is asked for. Both
 * Rattleamp.exe and the tests' stand-in for it use this. No Windows calls. */
#ifndef LETTERS_H
#define LETTERS_H
#include "ring.h"
#include "turn.h"
#include "wire.h"

/* What the two programs do in their own ways. */
struct host {
    /* Up to `size` bytes from the player, after waiting for the first. 0 when there will be no more. */
    size_t (*read)(uint8_t *to, size_t size);
    void (*lock)(void), (*unlock)(void);
    void (*news)(void);          /* Something has changed, for the sound thread. */
    void (*wait_for_room)(void); /* The ring is full. This waits for a moment, or until there is room. */
};

enum ending {
    PLAYER_ENDED,
    NEVER_BEGAN,   /* What came was no greeting, or there was nothing. */
    NOT_A_MESSAGE, /* The player isn't what it should be. */
};

/* Goes on until the messages end. `asked` is only touched under the lock. */
enum ending letters_read(const struct host *host, struct ring *ring, struct asked *asked);
#endif
