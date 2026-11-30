// A C function with no signature in the binary passes one of its own
// arguments on to an `int` parameter.
//
// The callee reads only w0 or w1, the low 32 bits. In a function with no
// signature `arg0` is the whole register it found on entry, so those low
// bits are its: the call passes the low 32 bits of the argument, read as
// a signed int.

#include <setjmp.h>
#include <stdlib.h>
#include <unistd.h>

static jmp_buf jb;

/// longjmp(jb, (int)v): never returns.
void lj(long v) { longjmp(jb, (int)v); }

/// close((int)fd), its result returned.
int closeIt(long fd) { return close((int)fd); }

/// close((int)(a + b)).
int closeSum(long a, long b) { return close((int)(a + b)); }

/// abs((int)(v >> 8)): bits 8 to 39 of v, the low 32 of the shift.
int absHigh(long v) { return abs((int)(v >> 8)); }
