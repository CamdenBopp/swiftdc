// Why a store to the function's own frame has no statement.
//
// swiftdc hides a frame store as a spill. The audit names the reason for
// each one, and the reason decides whether hiding it was right.
//
//   terminate   `strncpy(buf, s, 63); buf[63] = 0; return strlen(buf) + 1`:
//               the `strb wzr, [sp, #…]` between the calls is never loaded
//               back here and sits above an address both calls are given.
//               It is the terminator `strlen` reads: hidden today, and
//               the audit's finding.
//   build       fills a two-word struct and passes its address: the same.
//   relay       the same, storing a value kept in a callee-saved register
//               across a call. The register is the program's by then, so
//               the store is no save.
//   scratch     a volatile local it loads back itself: a local.
//   idle        returns nothing and calls nothing, so it takes the short
//               leaf path: its local is labelled there too.
//   fail_with   never returns, so the registers it saves for its caller
//               are never loaded back: saves all the same.
#include <string.h>

struct Pair { long first; long second; };
extern long consume(const struct Pair *pair);
extern long produce(void);
extern void report(const char *text);
extern void stop(void) __attribute__((noreturn));

unsigned long terminate(const char *s) {
    char buf[64];
    strncpy(buf, s, 63);
    buf[63] = 0;
    return strlen(buf) + 1;
}

long build(long x) {
    struct Pair pair = { x, 7 };
    return consume(&pair);
}

long scratch(long x) {
    volatile long kept = x;
    return kept + 1;
}

long relay(long x) {
    struct Pair pair;
    pair.first = produce();
    pair.second = x;
    return consume(&pair);
}

void fail_with(const char *s) {
    char buf[64];
    strncpy(buf, s, 63);
    buf[63] = 0;
    report(buf);
    stop();
}

void idle(void) {
    volatile long kept = 3;
    volatile long unused;
    unused = 4;
    (void)kept;
}
