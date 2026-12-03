// C functions that return a value swiftdc cannot spell. Each still
// returns one, and a bare `return` reads as a void function.
//
// cr_between (-O0): returns a > 5 && a < 100, built in w8 through a
// stack slot and `and w0, w8, #1`.
// cr_pick (-O0): returns 1 when a is negative and 2 otherwise, each from
// its own `mov w0`-through-a-slot path.
// cr_scale (-O2): returns cr_fuse(a) * a + b in d0 (fmadd), with x0 left
// over from nothing: the result is floating point only.
// cr_void (-O0/-O2): returns nothing; it ends right after a call.
// cr_ladder (-O2): returns cr_fuse(x) * x + 1.0 in d0 on each of three
// paths, which store to different globals and meet at one `ret`.
extern double cr_fuse(double);
extern void cr_sink(long);
long cr_g1, cr_g2, cr_g3;

int cr_between(long a) { return a > 5 && a < 100; }

int cr_pick(long a) {
    if (a < 0) return 1;
    return 2;
}

double cr_scale(double a, double b) { return cr_fuse(a) * a + b; }

void cr_void(long a) { cr_sink(a + 1); }

double cr_ladder(double x, long a) {
    double r = cr_fuse(x) * x + 1.0;
    if (a == 1) { cr_g1 = a; cr_g2 = a; return r; }
    if (a == 2) { cr_g3 = a; return r; }
    return r;
}
