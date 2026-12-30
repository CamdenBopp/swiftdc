// A C function built with AddressSanitizer keeps its shadow base in a
// callee-saved register and realigns its stack, so nothing in the image
// proves which registers it preserves, and its result is not offered as
// one. It still writes w0 after its last call:
//
//   konst:      mov w0, #0x2a ... ret      returns 42
//   plusOne:    add w0, w19, #1 ... ret    returns its argument plus one
//   nothing:    ... ret                    returns nothing; x0 is what
//                                          the last sanitizer call left
//
//   pair:       add x0, x19, #7; ...       returns two words; its caller
//                                          reads both, so x0 alone is not
//                                          the result and is not named
//
// The first two read as a bare `return`, the same as the third.
volatile long sanSeen;
__attribute__((noinline)) void sanSink(char *p, long n) { sanSeen = (long)p ^ n; }

int sanKonst(void) {
    char buf[8000];
    sanSink(buf, 0);
    return 42;
}

int sanPlusOne(int a) {
    char buf[8000];
    sanSink(buf, 1);
    return a + 1;
}

void sanNothing(void) {
    char buf[8000];
    sanSink(buf, 2);
}

struct SanPair { long a, b; };

__attribute__((noinline)) struct SanPair sanPair(long n) {
    char buf[8000];
    sanSink(buf, 3);
    return (struct SanPair){n + 7, n * 9};
}

long sanUsePair(long n) {
    struct SanPair p = sanPair(n);
    return p.a * 31 + p.b;
}
