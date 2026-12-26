/* A ring of bytes between two threads: one puts sound in, the other takes it out. No Windows calls.
 *
 * Only the putting thread changes `arrived`; only the taking thread changes `taken`. Both count bytes
 * since the program started, so they only grow, and byte number n is kept at n % RING_SIZE (a power of two). */
#ifndef RING_H
#define RING_H
#include <stdatomic.h>
#include <stddef.h>
#include <stdint.h>

#ifndef RING_SIZE
#define RING_SIZE 262144u /* 1.3 seconds of the largest format. It must be a power of two. */
#endif

_Static_assert(RING_SIZE >= 4 && (RING_SIZE & (RING_SIZE - 1)) == 0, "The ring's size must be a power of two.");

struct ring {
    uint8_t bytes[RING_SIZE];
    _Atomic uint64_t arrived, taken;
};

/* For the putting thread. Puts in as many of these bytes as there is room for, and says how many. */
size_t ring_put(struct ring *ring, const uint8_t *from, size_t size);
/* For the putting thread: the number of the next byte that will be put. */
uint64_t ring_end(const struct ring *ring);

/* For the taking thread. Takes out up to `size` bytes, but none with a number of `end` or more.
 * `end` is a value that the taking thread read from ring_end earlier. Says how many. */
size_t ring_take(struct ring *ring, uint64_t end, uint8_t *to, size_t size);
/* For the taking thread. Forgets every byte before number `point`, which ring_end once gave. */
void ring_drop_to(struct ring *ring, uint64_t point);
/* For the taking thread: how many bytes before `end` are waiting. */
size_t ring_waiting(const struct ring *ring, uint64_t end);
#endif
