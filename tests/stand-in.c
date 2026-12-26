/* A stand-in for Rattleamp.exe, for tests on Linux. It has the same code but for main.c: here there are POSIX threads,
 * and a pretend sound device that plays at the real speed into a file. play() repeats what main.c does with a plan, so what
 * main.c does when a device fails isn't tested here.
 *
 *   stand-in PLAYED LOG [TROUBLE] < messages > reports
 *
 * PLAYED gets every byte that left the pretend device, in order. LOG gets a line for each thing that was asked for, and
 * for each jump the place in PLAYED where it began. TROUBLE is one thing that goes wrong once a second of sound was played:
 *   stuck    it reports no more, and reads nothing for some seconds
 *   mark     a report that doesn't begin as it should
 *   toomuch  a report that more was heard than was sent
 *   none     there is no sound device any more
 *   pulled   the device fails while it gets sound, and works again a moment later */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include "../windows/letters.h"

static struct ring ring;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static struct asked asked;        /* Under the lock. */
static struct wire_report status; /* Under the lock. */
static _Atomic int ending = -1;
static _Atomic bool wrong; /* The trouble has begun. */
static const char *trouble = "";
static FILE *played, *notes;
static _Atomic long played_bytes;

static bool troubled(const char *by) { return wrong && strcmp(trouble, by) == 0; }

static int64_t now_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (int64_t)t.tv_sec * 1000 + t.tv_nsec / 1000000;
}

static size_t read_player(uint8_t *to, size_t size) {
    static bool slept;
    if (troubled("stuck") && !slept) slept = true, sleep(5);
    ssize_t count = read(0, to, size);
    return count > 0 ? (size_t)count : 0;
}
static void lock_asked(void) { pthread_mutex_lock(&lock); }
static void unlock_asked(void) { pthread_mutex_unlock(&lock); }
static void wait_for_room(void) { usleep(1000); }

/* Only this thread changes `asked`, so it may read it. */
static void news(void) {
    static struct asked before;
    if (asked.starts != before.starts) fprintf(notes, "start %u at %u\n", asked.jump, asked.rate);
    if (asked.paused != before.paused) fprintf(notes, "%s\n", asked.paused ? "pause" : "go on");
    if (asked.left != before.left || asked.right != before.right) fprintf(notes, "volume %u %u\n", asked.left, asked.right);
    fflush(notes);
    before = asked;
}

static void *reader(void *unused) {
    (void)unused;
    static const struct host host = {read_player, lock_asked, unlock_asked, news, wait_for_room};
    ending = letters_read(&host, &ring, &asked);
    return NULL;
}

/* The pretend device: a buffer of a tenth of a second that empties at the sound's own speed while it runs. */
static uint8_t device[48000 / 10 * WIRE_FRAME];
static uint32_t padding, capacity;
static struct turn turn;

static void device_plays(int64_t now) {
    static int64_t last;
    if (turn.running) {
        uint64_t frames = (uint64_t)(now - last) * turn.rate / 1000;
        if (frames > padding) frames = padding;
        fwrite(device, WIRE_FRAME, frames, played);
        played_bytes += (long)frames * WIRE_FRAME;
        memmove(device, device + frames * WIRE_FRAME, (padding - frames) * WIRE_FRAME);
        padding -= (uint32_t)frames;
        if (played_bytes >= (long)turn.rate * WIRE_FRAME) wrong = true;
    }
    last = now;
}

/* A copy of main.c's play, do_jump and do_turn, without Windows. */
static bool play(int64_t now) {
    static bool pulled;
    uint64_t end = ring_end(&ring);
    lock_asked();
    struct asked copy = asked;
    unlock_asked();
    uint64_t waiting = copy.starts != turn.starts ? 0 : ring_waiting(&ring, end) / WIRE_FRAME;
    struct todo todo = turn_plan(&turn, &copy, waiting, padding, capacity, now);
    if (todo.drop) {
        ring_drop_to(&ring, copy.point);
        padding = 0, capacity = turn.rate / 10;
        fprintf(notes, "jump %u %ld\n", turn.jump, played_bytes);
        fflush(notes);
        return true;
    }
    if (todo.stop) turn_stopped(&turn);
    if (todo.frames) {
        if (troubled("pulled") && !pulled) {
            /* What the device held is lost. What it was about to get is not. */
            pulled = true;
            fprintf(notes, "pulled %u\n", padding);
            padding = 0;
            turn_stopped(&turn);
            turn.dry = false;
            return false;
        }
        size_t got = ring_take(&ring, end, device + (size_t)padding * WIRE_FRAME, (size_t)todo.frames * WIRE_FRAME);
        if (got != (size_t)todo.frames * WIRE_FRAME) abort();
        turn_gave(&turn, todo.frames);
        padding += todo.frames;
    }
    if (todo.start) turn_started(&turn);
    return false;
}

static void *sound(void *unused) {
    (void)unused;
    turn_first(&turn);
    while (ending < 0) {
        int64_t now = now_ms();
        device_plays(now);
        while (play(now)) {}
        lock_asked();
        status.jump = turn.jump, status.heard = turn.heard, status.gaps = turn.gaps;
        if (troubled("none")) status.trouble = WIRE_NO_DEVICE;
        if (troubled("toomuch")) status.heard += 1000000;
        unlock_asked();
        usleep(10000);
    }
    return NULL;
}

int main(int count, char **arguments) {
    if (count < 3) return 2;
    played = fopen(arguments[1], "wb"), notes = fopen(arguments[2], "w");
    if (!played || !notes) return 2;
    if (count > 3) trouble = arguments[3];
    pthread_t one, two;
    if (pthread_create(&one, NULL, reader, NULL) || pthread_create(&two, NULL, sound, NULL)) return 2;
    while (ending < 0) {
        uint8_t bytes[WIRE_REPORT_SIZE];
        lock_asked();
        wire_report(bytes, &status);
        unlock_asked();
        if (troubled("mark")) bytes[0] = 0;
        if (!troubled("stuck") && write(1, bytes, sizeof bytes) != sizeof bytes) break;
        usleep(20000);
    }
    pthread_join(one, NULL);
    pthread_join(two, NULL);
    fclose(played);
    fprintf(notes, "%s\n", ending == PLAYER_ENDED ? "ended" : ending == NEVER_BEGAN ? "never began" : "not a message");
    fclose(notes);
    return 0;
}
