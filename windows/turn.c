#include "turn.h"

void turn_first(struct turn *turn) {
    *turn = (struct turn){.first = -1, .idle = -1};
}

uint32_t turn_wait(const struct turn *turn) {
    /* A short last piece begins after TURN_PATIENCE_MS, and by then nothing more may come to wake the thread. */
    return turn->first >= 0 && !turn->begun ? TURN_PATIENCE_MS / 4 : TURN_LOOK_MS;
}

void turn_gave(struct turn *turn, uint32_t frames) {
    turn->written += frames;
}

void turn_started(struct turn *turn) {
    turn->running = true, turn->idle = -1;
}

void turn_stopped(struct turn *turn) {
    turn->running = false, turn->idle = -1;
}

struct todo turn_plan(struct turn *turn, const struct asked *asked, uint64_t waiting, uint32_t padding,
                      uint32_t capacity, int64_t now) {
    struct todo todo = {0};
    if (asked->starts != turn->starts) {
        /* A jump: everything from before goes, in the ring and in the device, and the counting starts again. */
        todo.drop = true;
        todo.open = !turn->open || turn->rate != asked->rate;
        uint32_t gaps = turn->gaps;
        turn_first(turn);
        turn->starts = asked->starts, turn->jump = asked->jump, turn->rate = asked->rate;
        turn->open = true, turn->gaps = gaps;
        return todo; /* The caller comes straight back, with the new numbers. */
    }
    if (!turn->open) return todo;

    if (!turn->volume_set || turn->left != asked->left || turn->right != asked->right) {
        turn->left = asked->left, turn->right = asked->right, turn->volume_set = true;
        todo.volume = true;
    }
    if (padding > capacity) padding = capacity;
    /* The device can't hold more of this jump than it was given. */
    uint64_t ours = padding < turn->written ? padding : turn->written;
    if (asked->paused) {
        /* A stopped device keeps what it holds, and its clock stands still. */
        todo.stop = turn->running;
        return todo;
    }
    if (turn->written - ours > turn->heard) turn->heard = turn->written - ours;

    if (!turn->begun) {
        if (waiting > 0 && turn->first < 0) turn->first = now;
        bool enough = waiting >= (uint64_t)turn->rate * TURN_BEGIN_MS / 1000;
        bool long_enough = turn->first >= 0 && now - turn->first >= TURN_PATIENCE_MS;
        if (waiting == 0 || !(enough || long_enough)) return todo;
        turn->begun = true;
    }
    uint32_t room = capacity - padding;
    todo.frames = waiting < room ? (uint32_t)waiting : room;

    /* A real gap is silence in the middle: the device ran dry, and then more sound of the same jump came. */
    if (turn->running && padding == 0 && turn->written > 0) turn->dry = true;
    if (turn->dry && todo.frames > 0) {
        turn->dry = false;
        if (turn->gaps < UINT32_MAX) turn->gaps++;
    }

    if (!turn->running) {
        todo.start = todo.frames > 0 || padding > 0;
    } else if (todo.frames > 0 || padding > 0) {
        turn->idle = -1;
    } else if (turn->idle < 0) {
        turn->idle = now;
    } else {
        todo.stop = now - turn->idle >= TURN_IDLE_MS;
    }
    return todo;
}
