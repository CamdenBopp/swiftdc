#include "cxxmember.h"
// Out of line and not inlinable, so the Swift caller must make the call.
__attribute__((noinline)) long Counter::plus(long x) const { return n + x; }
__attribute__((noinline)) void Counter::bump(long by) { n += by; }
__attribute__((noinline)) long Counter::twice(long x) { return x * 2; }
__attribute__((noinline)) long freeTwice(long x) { return x * 2; }
