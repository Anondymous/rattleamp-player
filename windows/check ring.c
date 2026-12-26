/* For CBMC. One step from ANY state that keeps the ring's rule leads to a state that keeps it, and what
 * comes out is what went in. As every run starts in such a state (all zero), this covers runs of any length.
 *
 * The rule: taken <= arrived <= taken + RING_SIZE, and byte number n, for taken <= n < arrived, is at n % RING_SIZE.
 * The second half is followed for one byte number `watched` that CBMC picks freely, so it holds for all. */
#include "ring.h"

#include <assert.h>
#include <stdbool.h>

#ifndef MOST
#define MOST (RING_SIZE + 3) /* The most bytes one call is asked for: more than the ring holds. */
#endif

uint64_t nondet_u64(void);
size_t nondet_size(void);
uint8_t nondet_u8(void);
int nondet_int(void);

/* Not set to anything, which to CBMC means: any value at all. */
static struct ring ring;
struct ring nondet_ring(void);

static bool holds(uint64_t watched, uint8_t value) {
    uint64_t arrived = ring.arrived, taken = ring.taken;
    if (taken > arrived || arrived - taken > RING_SIZE) return false;
    if (watched >= taken && watched < arrived && ring.bytes[watched & (RING_SIZE - 1)] != value) return false;
    return true;
}

int main(void) {
    uint64_t watched = nondet_u64();
    uint8_t value = nondet_u8();
    ring = nondet_ring();
    /* Any state at all that keeps the rule. The counters could only wrap after 2^63 bytes: millions of years. */
    __CPROVER_assume(ring.arrived < (1ull << 62));
    __CPROVER_assume(holds(watched, value));
    uint64_t arrived = ring.arrived, taken = ring.taken;

    uint8_t sound[MOST];
    size_t size = nondet_size();
    __CPROVER_assume(size <= MOST);
    int step = nondet_int();
    if (step == 0) {
        /* Put. If the watched byte is among those put now, this is where it gets its value. */
        if (watched >= arrived && watched - arrived < size) __CPROVER_assume(sound[watched - arrived] == value);
        size_t count = ring_put(&ring, sound, size);
        assert(count <= size && count <= RING_SIZE - (arrived - taken));
        assert(count == size || ring.arrived - ring.taken == RING_SIZE); /* It only puts less when it is full. */
        assert(ring.arrived == arrived + count && ring.taken == taken);
        /* A byte beyond what was put has no value yet. */
        if (watched >= arrived + count) return 0;
    } else if (step == 1) {
        /* Take, up to an end that the putting thread reported at some earlier moment. */
        uint64_t end = nondet_u64();
        __CPROVER_assume(end <= arrived);
        size_t count = ring_take(&ring, end, sound, size);
        assert(count <= size);
        assert(ring.taken == taken + count && ring.arrived == arrived);
        assert(count == 0 || ring.taken <= end);                          /* Nothing from beyond the end. */
        assert(count == size || ring.taken >= end);                       /* It only takes less when no more is waiting. */
        /* Byte k that comes out is byte number taken + k: each once, in order, none skipped. */
        if (watched >= taken && watched - taken < count) assert(sound[watched - taken] == value);
    } else {
        /* Drop everything before a point that the putting thread reported. */
        uint64_t point = nondet_u64();
        __CPROVER_assume(point <= arrived);
        ring_drop_to(&ring, point);
        assert(ring.arrived == arrived && ring.taken >= taken && ring.taken >= point);
        assert(ring.taken == taken || ring.taken == point);
    }
    assert(holds(watched, value));
    return 0;
}
