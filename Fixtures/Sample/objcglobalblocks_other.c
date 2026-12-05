// NEGATIVE control for objcglobalblocks.m: a literal with every field of a
// global block, whose isa binds `_NSConcreteGlobalBlock` from
// libObjCGlobalBlocksFakeRuntime.dylib (first on the link line) and not from
// libSystem. TRUE: it is not a block the runtime knows; neg_other_library
// passes its address to fake_take and returns 1.
extern void *_NSConcreteGlobalBlock[];
extern void fake_take(const void *);
struct FakeBlock { void *isa; int flags; int reserved; void *invoke; void *descriptor; };
struct FakeDesc { unsigned long reserved; unsigned long size; };
static long other_invoke(void *self, long x) { (void)self; return x + 1; }
static const struct FakeDesc other_desc = { 0, sizeof(struct FakeBlock) };
const struct FakeBlock other_block = { _NSConcreteGlobalBlock, 0x50000000, 0, (void *)other_invoke, (void *)&other_desc };
long neg_other_library(void) { fake_take(&other_block); return 1; }
