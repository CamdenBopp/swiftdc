// A stored floating-point register is named only while it still holds
// what arrived in it.
//
// A function with no signature has no other name for an incoming `d0`,
// so an unproven `d0` reads as the argument.
//
//   keep        `g_double = x`: `str d0, [x8]`. d0 is the argument:
//               `mem64[&g_double] = d0`.
//   convert     `g_long = (long)x`: `fcvtzs d0, d0; str d0, [x8]` (the
//               conversion stays in the vector register). The stored
//               value is the converted integer, not the argument. It is
//               unproven, so it has no name: `mem64[&g_long] = ?`.
//   scale       `g_double = x * y`: `fmul d0, d0, d1; str d0, [x8]`: the
//               product, unproven here: `?`.
//   keep_call / convert_call   the same two stores in a function that
//               calls, which takes the full enrichment instead of the
//               leaf path.
//   second      `g_double = y`: `str d1, [x8]`, d1 never written: `d1`.
//   convert_second   `g_long = (long)y`: `fcvtzs d1, d1; str d1, [x8]`: `?`.
//   scratch     written in assembly so the conversion lands in d17, which
//               returns nothing: `fcvtzs d17, d0; str d17, [x1]`. No fact
//               is known at its return, so it takes the short leaf path:
//               `mem64[arg1] = ?` there too.
long g_long;
double g_double;
extern void note(void);

void keep(double x) { g_double = x; }
void convert(double x) { g_long = (long)x; }
void scale(double x, double y) { g_double = x * y; }
void second(double x, double y) { g_double = y; }
void keep_call(double x) { g_double = x; note(); }
void convert_call(double x) { g_long = (long)x; note(); }
void convert_second(double x, double y) { g_long = (long)y; }
void scratch(double x, long *out) { __asm__ volatile("fcvtzs d17, d0\n str d17, [x1]"); }
