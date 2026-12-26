/* For CBMC: inbox_used from any state. What is left is the same bytes, in the same order, at the front. */
#include "wire.h"

#include <assert.h>

size_t nondet_size(void);
struct inbox nondet_inbox(void);

int main(void) {
    struct inbox inbox = nondet_inbox();
    __CPROVER_assume(inbox.have <= INBOX_SIZE);
    size_t size = nondet_size(), watched = nondet_size(), have = inbox.have;
    __CPROVER_assume(watched < have);
    uint8_t value = inbox.bytes[watched];
    inbox_used(&inbox, size);
    assert(inbox.have == (size > have ? 0 : have - size));
    if (watched >= size) assert(inbox.bytes[watched - size] == value);
    return 0;
}
