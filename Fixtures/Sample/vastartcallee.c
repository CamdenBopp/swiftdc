// A C variadic defined in the image. On Apple arm64 every variadic argument
// goes on the stack ([sp], [sp+8], …), never in x1-x7 or v0-v7. The callee's
// va_start does not load from that area: it makes its address
// (`add x8, sp, #0x10; str x8, [sp, #8]` at -O2) and reads through the saved
// pointer. So the body has no direct incoming-stack load, and its calls
// rendered complete with the named arguments only: `vsum(3)`.
#include <stdarg.h>
#include <stdio.h>

// TRUE: the sum of the n ints after n.
__attribute__((noinline)) int vsum(int n, ...) {
    va_list ap; va_start(ap, n);
    int s = 0;
    for (int i = 0; i < n; i++) s += va_arg(ap, int);
    va_end(ap);
    return s;
}
// TRUE: w0 = 3, [sp] = 10, [sp+8] = 20, [sp+16] = 30.
__attribute__((noinline)) int use_vsum(void) { return vsum(3, 10, 20, 30); }

// TRUE: the sum of the n doubles after n. They are on the stack too.
__attribute__((noinline)) double vdsum(int n, ...) {
    va_list ap; va_start(ap, n);
    double s = 0;
    for (int i = 0; i < n; i++) s += va_arg(ap, double);
    va_end(ap);
    return s;
}
// TRUE: w0 = 2, [sp] = 1.5, [sp+8] = 2.5.
__attribute__((noinline)) double use_vdsum(void) { return vdsum(2, 1.5, 2.5); }

// TRUE: ignores its named argument and sums ints up to a zero.
__attribute__((noinline)) int vsent(int unused, ...) {
    va_list ap; va_start(ap, unused);
    int s = 0, v;
    while ((v = va_arg(ap, int)) != 0) s += v;
    va_end(ap);
    return s;
}
// TRUE: w0 = 9, [sp] = 4, [sp+8] = 5, [sp+16] = 0.
__attribute__((noinline)) int use_vsent(void) { return vsent(9, 4, 5, 0); }

// TRUE: hands the format and the list to vprintf.
__attribute__((noinline)) void logv(const char *fmt, ...) {
    va_list ap; va_start(ap, fmt); vprintf(fmt, ap); va_end(ap);
}
// TRUE: a at [sp], b at [sp+8].
__attribute__((noinline)) void use_logv(int a, long b) { logv("x=%d y=%ld\n", a, b); }

// TRUE: reads the first variadic word only.
__attribute__((noinline)) long vfirst(long tag, ...) {
    va_list ap; va_start(ap, tag); long v = va_arg(ap, long); va_end(ap); return v + tag;
}
__attribute__((noinline)) long use_vfirst(void) { return vfirst(1, 42); }

// Controls: fixed arity, register arguments only. Their calls are complete.
__attribute__((noinline)) int fixed1(int n) { return n * 3 + 1; }
__attribute__((noinline)) int use_fixed1(void) { return fixed1(3); }
__attribute__((noinline)) long two(long a, long b) { return a * 3 + b; }
__attribute__((noinline)) long use_two(void) { return two(4, 9); }
// Control: the address of a local is below the entry sp. It is not the
// caller's outgoing area.
void fill(long *p);
__attribute__((noinline)) long locals(long a) { long buf[4]; fill(buf); return buf[0] + a; }
__attribute__((noinline)) long use_locals(void) { return locals(5); }
