// A caller that returns right after a call, x21 untouched, reads x21 as
// a possible forwarded Swift error (CalleeRegisterSummary.resultReads).
// For a callee whose body leaves x21 alone that read proves nothing, so
// it must not hide what x0 holds at the callee's return.
//
// pick2: `use2` reads w0 (`bl pick2; add w0, w0, #1; ret`), reads
// {x0, x21}. True: pick2 returns p[1] or p[0] * 3 in w0; renders
// `return // x0 = ?`, never a bare `return`.
// csum: `ccall` only returns after the call, reads {x21}. True: csum
// returns its va_list sum in w0.
// pair: `usePair` reads x0 and x1, a two-word result; no comment.
#include <stdarg.h>

__attribute__((noinline)) int pick2(int *p, int n) {
    int s = 0;
    if (n > 2) s = p[1]; else s = p[0] * 3;
    return s;
}
int use2(int *p) { return pick2(p, 3) + 1; }

__attribute__((noinline)) int csum(int n, ...) {
    va_list ap; va_start(ap, n);
    int s = 0;
    for (int i = 0; i < n; i++) s += va_arg(ap, int);
    va_end(ap);
    return s;
}
int ccall(void) { return csum(3, 10, 20, 30); }

struct Two { long a, b; };
__attribute__((noinline)) struct Two pair(long *p, long n) {
    struct Two t = { p[0] + n, p[1] * n };
    return t;
}
long usePair(long *p) { struct Two t = pair(p, 3); return t.a ^ t.b; }
