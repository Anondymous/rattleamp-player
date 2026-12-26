// The two open files that lead to Rattleamp.exe. Reading and writing them must never wait, and C says whether
// something went wrong in a way that Rattle can't reach.

#include <errno.h>
#include <fcntl.h>
#include <stddef.h>
#include <unistd.h>

static int prepare(int file) {
    int flags = fcntl(file, F_GETFL);
    // No program that this one starts may get them: the decoder reads files that nobody trusts.
    return flags >= 0 && fcntl(file, F_SETFL, flags | O_NONBLOCK) == 0 && fcntl(file, F_SETFD, FD_CLOEXEC) == 0;
}

// Makes both ready. 0 if one of them isn't open.
int rattleamp_wires(int from, int to) {
    return prepare(from) && prepare(to);
}

enum { NOTHING_NOW = -1, ENDED = -2 };

static long told(ssize_t count) {
    if (count > 0) return count;
    return count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) ? NOTHING_NOW : ENDED;
}

// Takes what is there, at most `size` bytes, or tells that there is nothing now or never will be.
long rattleamp_take(int from, void *into, size_t size) {
    return told(read(from, into, size));
}

// Gives as many of these bytes as there is room for now.
long rattleamp_give(int to, const void *bytes, size_t size) {
    return told(write(to, bytes, size));
}
