/* The messages between the player (in Linux) and this program (in Windows). No Windows calls.
 * All numbers are little-endian. Nothing here trusts what arrives.
 *
 * From the player: 8 bytes of greeting, then messages. Each is a 4-byte header (kind, a zero byte, and the
 * 16-bit length of what follows), and then:
 *   Start   8 bytes   the jump's number, and the sound's rate. Everything before it is dropped.
 *   Sound   4 to 4096 bytes, in whole frames of two 16-bit samples (left, right).
 *   Pause   1 byte    1 to pause, 0 to go on.
 *   Volume  4 bytes   left and right, each 0 to 32768 (which is full).
 * To the player: reports of 28 bytes, always the same shape (see wire_report). */
#ifndef WIRE_H
#define WIRE_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define WIRE_GREETING "RAsound1"
#define WIRE_GREETING_SIZE 8
#define WIRE_HEADER 4
#ifndef WIRE_MOST_SOUND
#define WIRE_MOST_SOUND 4096
#endif
#define WIRE_LARGEST (WIRE_HEADER + WIRE_MOST_SOUND)
#define WIRE_FRAME 4
#define WIRE_LOWEST_RATE 8000
#define WIRE_HIGHEST_RATE 48000
#define WIRE_FULL_VOLUME 32768
#define WIRE_REPORT_SIZE 28
#define WIRE_REPORT_MARK 0x70724152u /* "RArp" */

enum wire_kind {
    WIRE_MORE,   /* The message isn't all there yet. */
    WIRE_BAD,    /* This is no message. Nothing after it can be trusted either. */
    WIRE_START, WIRE_SOUND, WIRE_PAUSE, WIRE_VOLUME, /* These four are the kind bytes: 2 to 5. */
};

struct wire_message {
    enum wire_kind kind;
    size_t size;          /* The whole message, with its header. 0 for WIRE_MORE and WIRE_BAD. */
    uint32_t jump, rate;  /* Start. */
    size_t sound_size;    /* Sound: it is the bytes from WIRE_HEADER on. */
    bool paused;          /* Pause. */
    uint16_t left, right; /* Volume. */
};

/* Whether these 8 bytes are the greeting. */
bool wire_greeted(const uint8_t *bytes);
/* Reads the message that starts at `bytes`, of which `have` bytes have arrived. */
struct wire_message wire_next(const uint8_t *bytes, size_t have);

enum wire_trouble { WIRE_FINE, WIRE_NO_DEVICE, WIRE_DEVICE_REFUSED, WIRE_BAD_MESSAGE };

struct wire_report {
    uint32_t jump;    /* The last Start that the sound device has acted on. */
    uint64_t heard;   /* Frames of that jump that have left the device's buffer. */
    uint32_t gaps;    /* Times the device ran dry in the middle of sound, since the program started. */
    uint32_t trouble; /* A wire_trouble. */
    uint32_t detail;  /* Windows' own error number for it. */
};

void wire_report(uint8_t out[WIRE_REPORT_SIZE], const struct wire_report *report);

/* What has arrived and not been read as messages yet. */
#ifndef INBOX_SIZE
#define INBOX_SIZE (2 * WIRE_LARGEST)
#endif
struct inbox { uint8_t bytes[INBOX_SIZE]; size_t have; };
/* Forgets the first `size` bytes, which must be there, and moves the rest to the front. */
void inbox_used(struct inbox *inbox, size_t size);
#endif
