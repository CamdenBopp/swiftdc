// x0 at a return that the function did not write after its last call
// (-O0 and -O1, no stack protector). sink(_:_:) is in this image and
// provably leaves x0 alone, so after `bl _sink` x0 still holds the first
// argument the caller passed: the buffer. keepFP writes d0 after the
// call, so d0 is its result and the leftover x0 is not.
//
// True behaviour: keepFP returns a + b + buf[5] in d0. keepInt returns
// a + buf[5] in x0. noResult returns nothing (x0 still holds buf). konst
// returns 42, written after the call.
volatile long g_stale_sink;
__attribute__((noinline)) void staleSink(void *p, long n) { g_stale_sink = (long)p ^ n; }
double keepFP(double a, double b) { char buf[64]; staleSink(buf, 1); return a + b + buf[5]; }
long keepInt(long a) { char buf[64]; staleSink(buf, 1); return a + buf[5]; }
void noResult(long a) { char buf[64]; staleSink(buf, a); g_stale_sink = buf[3]; }
long konst(long a) { char buf[64]; staleSink(buf, a); return 42; }
// Both registers written after the call (`mov x0, #7`, then d0): nothing
// says which is the result, so the known x0 is still what is shown.
double bothWritten(double a) { char buf[64]; staleSink(buf, 1); __asm__ volatile("mov x0, #7"); return a + buf[5]; }
