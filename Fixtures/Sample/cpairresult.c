// A C function that returns a struct of two longs hands back one member in
// each of x0 and x1. Its symbol has no signature, so only its callers say
// so: `bl _cpair_make; sub x0, x0, x1` reads x1 after the call, which
// compiled code does only when the callee returns something there. x0
// alone is then the first member, never the whole result.

struct CPair { long a, b; };

__attribute__((noinline)) struct CPair cpair_make(long n) {
    struct CPair p = { n * 3, n + 11 };
    return p;
}

// One word: no caller reads x1 after it, and x0 is its result.
__attribute__((noinline)) long cpair_one(long n) { return n * 7; }

// True: cpair_make(n).a + m
long cpair_first(long n, long m) { return cpair_make(n).a + m; }

// True: cpair_make(n).b + m
long cpair_second(long n, long m) { return cpair_make(n).b + m; }

// True: p.a - p.b
long cpair_diff(long n) { struct CPair p = cpair_make(n); return p.a - p.b; }

// True: cpair_one(n) + m
long cpair_one_use(long n, long m) { return cpair_one(n) + m; }
