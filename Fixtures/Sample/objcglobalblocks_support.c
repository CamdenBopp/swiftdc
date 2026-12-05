// Support dylib so repro.m links two-level with chained fixups.
void sink(long x) { (void)x; }
void take_block(long (^b)(long)) { (void)b; }
void take_ptr(const void *p) { (void)p; }
// Something for a pointer with an addend to bind to.
long block_anchor[8];
