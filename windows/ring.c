#include "ring.h"

#include <string.h>

size_t ring_put(struct ring *ring, const uint8_t *from, size_t size) {
    uint64_t at = atomic_load(&ring->arrived);
    /* A `taken` that is a moment old only makes the room look smaller. */
    size_t room = RING_SIZE - (size_t)(at - atomic_load(&ring->taken));
    if (size > room) size = room;
    size_t offset = (size_t)(at & (RING_SIZE - 1)), first = RING_SIZE - offset;
    if (first > size) first = size;
    memcpy(ring->bytes + offset, from, first);
    memcpy(ring->bytes, from + first, size - first);
    atomic_store(&ring->arrived, at + size);
    return size;
}

uint64_t ring_end(const struct ring *ring) {
    return atomic_load(&ring->arrived);
}

size_t ring_waiting(const struct ring *ring, uint64_t end) {
    uint64_t at = atomic_load(&ring->taken);
    return end > at ? (size_t)(end - at) : 0;
}

size_t ring_take(struct ring *ring, uint64_t end, uint8_t *to, size_t size) {
    uint64_t at = atomic_load(&ring->taken);
    size_t waiting = ring_waiting(ring, end);
    if (size > waiting) size = waiting;
    size_t offset = (size_t)(at & (RING_SIZE - 1)), first = RING_SIZE - offset;
    if (first > size) first = size;
    memcpy(to, ring->bytes + offset, first);
    memcpy(to + first, ring->bytes, size - first);
    atomic_store(&ring->taken, at + size);
    return size;
}

void ring_drop_to(struct ring *ring, uint64_t point) {
    if (point > atomic_load(&ring->taken)) atomic_store(&ring->taken, point);
}
