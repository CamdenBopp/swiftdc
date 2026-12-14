// A `_Block_copy` defined in the image is not the library's: its result is
// whatever this function returns, and a call through +0x10 of it is no
// block invoke.

struct Block {
    void *isa;
    int flags, reserved;
    long (*invoke)(void *, long);
};

long bioTotal;
__attribute__((noinline)) void bioSink(long a, long b) { bioTotal += a + b; }
void *bioHeap;
// It returns another object, so its result is its own value, not its argument.
__attribute__((noinline)) void *_Block_copy(const void *p) { bioTotal += (long)p; return bioHeap; }

long ownCopyInvoke(struct Block *b, long x, long sentinel) {
    struct Block *c = _Block_copy(b);
    long r = c->invoke(c, x);
    bioSink(r, sentinel);
    return r;
}
