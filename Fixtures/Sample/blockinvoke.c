// A block's invoke: `c = _Block_copy(b); c->invoke(c, x)` loads the word at
// +0x10 of the copy and calls it with the copy itself in x0. Only that
// shape is a block invoke. The others here call through the same kind of
// load and are not one.

struct Block {
    void *isa;
    int flags, reserved;
    long (*invoke)(void *, long);
    long (*other)(void *, long);
};

extern void *_Block_copy(const void *);
long biTotal;
__attribute__((noinline)) void biSink(long a, long b) { biTotal += a + b; }

// True: c->invoke(c, x), then biSink(result, sentinel).
long realInvoke(struct Block *b, long x, long sentinel) {
    struct Block *c = _Block_copy(b);
    long r = c->invoke(c, x);
    biSink(r, sentinel);
    return r;
}

// The word at +0x18 is not the invoke field.
long wrongField(struct Block *b, long x, long sentinel) {
    struct Block *c = _Block_copy(b);
    long r = c->other(c, x);
    biSink(r, sentinel);
    return r;
}

// x0 is another object, not the block whose invoke word is called.
long wrongObject(struct Block *b, struct Block *o, long x, long sentinel) {
    struct Block *c = _Block_copy(b);
    long r = c->invoke(o, x);
    biSink(r, sentinel);
    return r;
}

// The object is another call's result, not a copied block.
extern void *malloc(unsigned long);
long notACopy(long x, long sentinel) {
    struct Block *c = malloc(sizeof(struct Block));
    long r = c->invoke(c, x);
    biSink(r, sentinel);
    return r;
}
