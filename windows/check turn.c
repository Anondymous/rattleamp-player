/* For CBMC: one turn from any state that keeps the rule (heard <= written), with any request and any numbers
 * from the device. */
#include "turn.h"

#include <assert.h>

struct turn nondet_turn(void);
struct asked nondet_asked(void);
uint64_t nondet_u64(void);
uint32_t nondet_u32(void);
int64_t nondet_i64(void);
bool nondet_bool(void);

static bool rule(const struct turn *turn) {
    return turn->heard <= turn->written && (turn->open || !turn->running);
}

int main(void) {
    struct turn turn = nondet_turn(), before;
    struct asked asked = nondet_asked();
    uint64_t waiting = nondet_u64();
    uint32_t padding = nondet_u32(), capacity = nondet_u32();
    int64_t now = nondet_i64();
    __CPROVER_assume(rule(&turn) && turn.written < (1ull << 62));
    __CPROVER_assume(waiting <= (1ull << 32)); /* The ring is far smaller. */
    __CPROVER_assume(asked.rate >= 8000 && asked.rate <= 48000); /* wire_next lets no other rate through. */
    __CPROVER_assume(!turn.open || (turn.rate >= 8000 && turn.rate <= 48000));
    __CPROVER_assume(now >= 0 && turn.first >= -1 && turn.first <= now && turn.idle >= -1 && turn.idle <= now);
    before = turn;

    struct todo todo = turn_plan(&turn, &asked, waiting, padding, capacity, now);

    assert(rule(&turn));
    if (padding > capacity) padding = capacity; /* As turn_plan reads it. */
    assert(todo.frames <= waiting);                                  /* Never more than the ring has. */
    assert(todo.frames == 0 || todo.frames <= capacity - padding);   /* Never more than the device has room for. */
    assert(turn.written == (todo.drop ? 0 : before.written));
    if (todo.drop) {
        assert(turn.heard == 0 && todo.frames == 0 && !turn.running && turn.jump == asked.jump && turn.rate == asked.rate);
        assert(!todo.start && !todo.stop);
    } else {
        assert(turn.heard >= before.heard);                          /* The clock never runs backwards within a jump. */
        assert(turn.jump == before.jump && turn.rate == before.rate && !todo.open);
    }
    if (asked.paused) assert(todo.frames == 0 && !todo.start && (todo.stop || todo.drop || !turn.running));
    if (!before.open && !todo.drop) assert(todo.frames == 0 && !todo.start);
    assert(turn.gaps >= before.gaps && turn.gaps - before.gaps <= 1);
    assert(!(todo.start && todo.stop) && !(todo.stop && todo.frames > 0));

    /* What the caller then says that it did, whatever part of it worked. */
    if (nondet_bool()) turn_gave(&turn, todo.frames);
    if (todo.start && nondet_bool()) turn_started(&turn);
    if (todo.stop || nondet_bool()) turn_stopped(&turn);
    assert(rule(&turn));
    return 0;
}
