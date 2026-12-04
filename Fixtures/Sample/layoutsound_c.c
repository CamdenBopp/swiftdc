// A call through a function pointer parameter (-O2): `mov x8, x0; mov x0,
// x1; mov x1, x2; blr x8`. x2 still holds b from the entry; f receives a
// and b in x0 and x1, and nothing it is passed is known to be in x2.
typedef int (*layout_binop)(int, int);
__attribute__((noinline)) int layout_apply(layout_binop f, int a, int b) { return f(a, b) + 1; }
