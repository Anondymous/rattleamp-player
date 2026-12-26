/* What the sound thread does each time it wakes, as a decision with no Windows calls in it: given what
 * the player has asked for and how full things are, what to do to the sound device and how much to hand it. */
#ifndef TURN_H
#define TURN_H
#include <stdbool.h>
#include <stdint.h>

/* What the player has asked for. The reading thread writes it under a lock; the sound thread copies it. */
struct asked {
    uint32_t starts;      /* How many Start messages there have been. */
    uint32_t jump, rate;  /* From the last one. */
    uint64_t point;       /* The ring's end when it came: everything before is to be dropped. */
    bool paused;
    uint16_t left, right; /* Volume, 0 to 32768. */
};

/* What the sound thread knows. `heard` never passes `written`. */
struct turn {
    uint32_t starts, jump, rate;
    bool open, running, begun, dry, volume_set;
    uint16_t left, right;
    uint64_t written, heard; /* Frames of this jump: handed to the device, and out of its buffer again. */
    uint32_t gaps;           /* For the report. */
    int64_t first;           /* When this jump's first sound was seen waiting, or -1. */
    int64_t idle;            /* Since when the running device has had nothing to play, or -1. */
};

struct todo {
    bool drop;        /* Forget the ring up to `point`, and empty the device (or open it, at `rate`). */
    bool open;
    bool stop, start; /* Stop before anything else; start after the frames are handed over. */
    bool volume;
    uint32_t frames;  /* How many frames to move from the ring to the device. */
};

#define TURN_BEGIN_MS 100 /* This much has to wait before a jump's sound begins... */
#define TURN_PATIENCE_MS 200 /* ...unless this long has passed since its first sound came. */
#define TURN_LOOK_MS 1000 /* How often to look while nothing happens. */
#define TURN_IDLE_MS 1000 /* A device with nothing to play stops after this long, so that the PC may sleep. */

/* Decides, and counts what was heard. `waiting`: frames in the ring. `padding`: frames in the device's buffer, of `capacity`. `now`: milliseconds. */
struct todo turn_plan(struct turn *turn, const struct asked *asked, uint64_t waiting, uint32_t padding,
                      uint32_t capacity, int64_t now);
void turn_first(struct turn *turn);
/* How many milliseconds from now to look again, if nothing wakes the thread before. */
uint32_t turn_wait(const struct turn *turn);
/* The caller tells what it has really done, as any call to the device can fail. */
void turn_gave(struct turn *turn, uint32_t frames); /* These left the ring, for the device. */
void turn_started(struct turn *turn);
void turn_stopped(struct turn *turn); /* Also when the device was closed. */
#endif
