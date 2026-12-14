// Global block ABI fixture for sprint #183 (F11-a).
//
// Lowering: a block literal is { isa, int flags, int reserved, invoke,
// descriptor, captures... }. A block with no captures is a static
// `___block_literal_global*` in __DATA_CONST,__const whose isa slot binds
// __NSConcreteGlobalBlock (libSystem) and whose +0x10 slot rebases to its
// `___<fn>_block_invoke`; +0x18 rebases to a descriptor { reserved, size }.
// A capturing block is built in the frame by stores of
// __NSConcreteStackBlock (loaded from the GOT), flags, the invoke address
// and the descriptor address, then the captures from +0x20.
//
// Build (each of -O0 -O1 -O2 -Os checked; the renders are the same defect
// at every level):
//   xcrun clang -dynamiclib -fblocks -O1 support.c -o libsupport.dylib \
//     -install_name @rpath/libsupport.dylib
//   xcrun clang -fobjc-arc -fblocks -dynamiclib -O<n> repro.m \
//     -framework Foundation -L. -lsupport -o repro_O<n>.dylib
//   xcrun strip -x -o repro_O<n>_stripped.dylib repro_O<n>.dylib
//
// The use is dispatch_async wherever a negative control needs its argument
// shown: swiftdc knows that callee's arity, and prints `…` for the
// arguments of the unknown imports take_block/take_ptr.
//
// TRUE behaviour of each function is in the comment above it.
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <Block.h>

extern void sink(long);
extern void take_block(long (^)(long));
extern void take_ptr(const void *);
#define AS_BLOCK(p) ((__bridge dispatch_block_t)(void *)(p))

// ---- #183: global blocks ------------------------------------------------

// A mutable exported block variable. TRUE: loads g_block and calls whatever
// block it holds then; ___g_block_block_invoke only if nobody reassigned it.
// The indirect call must stay unresolved.
long (^g_block)(long) = ^long(long x) { return x + 3; };
long call_global_var(void) { return g_block(7); }

// A const block variable: the slot is in __DATA_CONST. TRUE: calls
// ___g_const_block_invoke(block, 7) == 16.
long (^const g_const)(long) = ^long(long x) { return x + 9; };
long call_global_const(void) { return g_const(7); }

// TRUE: dispatch_async(q, <global literal whose invoke calls sink(1)>).
void pass_dispatch(dispatch_queue_t q) {
    dispatch_async(q, ^{ sink(1); });
}

// TRUE: [arr enumerateObjectsUsingBlock:<global literal>].
void pass_enumerate(NSArray *arr) {
    [arr enumerateObjectsUsingBlock:^(id obj, NSUInteger idx, BOOL *stop) {
        sink((long)idx);
    }];
}

// TRUE: a local capture-free block called directly: 12. Folded to a
// constant from -O1; at -O0 objc_retainBlock(<global literal>) then an
// indirect call through the retained copy's invoke.
long call_direct(void) {
    long (^b)(long) = ^long(long x) { return x + 5; };
    return b(7);
}

// TRUE: passes a capture-free global literal to an unknown C function.
void pass_plain(void) {
    take_block(^long(long x) { return x * 2; });
}

// NEGATIVE: a struct that only looks like a block. Its first word is a
// rebase to a local object, not a bind of __NSConcreteGlobalBlock.
static long fake_invoke(void *self, long x) { return x + 100; }
static long fake_isa_storage[4];
struct FakeBlock { void *isa; int flags; int reserved; void *invoke; void *descriptor; };
struct FakeDesc { unsigned long reserved; unsigned long size; };
static const struct FakeDesc fake_desc = { 0, sizeof(struct FakeBlock) };
const struct FakeBlock fake_block = { fake_isa_storage, 0x50000000, 0, (void *)fake_invoke, (void *)&fake_desc };
void neg_fake_isa(dispatch_queue_t q) { dispatch_async(q, AS_BLOCK(&fake_block)); }

extern void *_NSConcreteGlobalBlock[];
extern void *_NSConcreteStackBlock[];

// POSITIVE: a hand-written literal with every proof in place (the isa bind,
// BLOCK_IS_GLOBAL, invoke at a function start, a 32-byte descriptor, here
// in __TEXT,__const because it holds no pointer). TRUE: by the block ABI
// this is a global block whose invoke is fake_invoke.
const struct FakeBlock hand_block = { _NSConcreteGlobalBlock, 0x50000000, 0, (void *)fake_invoke, (void *)&fake_desc };
void pos_hand_built(dispatch_queue_t q) { dispatch_async(q, AS_BLOCK(&hand_block)); }

// NEGATIVE: the isa slot binds __NSConcreteGlobalBlock, but the invoke slot
// points at data.
static long not_code[2] = { 1, 2 };
const struct FakeBlock bad_invoke_block = { _NSConcreteGlobalBlock, 0x50000000, 0, (void *)not_code, (void *)&fake_desc };
void neg_invoke_in_data(dispatch_queue_t q) { dispatch_async(q, AS_BLOCK(&bad_invoke_block)); }

// NEGATIVE: isa binds __NSConcreteGlobalBlock, invoke points one
// instruction past a function start.
const struct FakeBlock mid_invoke_block = { _NSConcreteGlobalBlock, 0x50000000, 0, (void *)((char *)fake_invoke + 4), (void *)&fake_desc };
void neg_invoke_mid_function(dispatch_queue_t q) { dispatch_async(q, AS_BLOCK(&mid_invoke_block)); }

// NEGATIVE: isa and invoke are right, the flags do not say BLOCK_IS_GLOBAL.
const struct FakeBlock bad_flags_block = { _NSConcreteGlobalBlock, 0x40000000, 0, (void *)fake_invoke, (void *)&fake_desc };
void neg_flags_not_global(dispatch_queue_t q) { dispatch_async(q, AS_BLOCK(&bad_flags_block)); }

// NEGATIVE: isa, flags and invoke are right, the descriptor's size is
// smaller than a block header.
static const struct FakeDesc small_desc = { 0, 8 };
const struct FakeBlock bad_desc_block = { _NSConcreteGlobalBlock, 0x50000000, 0, (void *)fake_invoke, (void *)&small_desc };
void neg_descriptor_too_small(dispatch_queue_t q) { dispatch_async(q, AS_BLOCK(&bad_desc_block)); }

// NEGATIVE: a well-formed literal in writable __DATA,__data: the program
// can rewrite its invoke slot, so the image proves only its initial value.
struct FakeBlock writable_block = { _NSConcreteGlobalBlock, 0x50000000, 0, (void *)fake_invoke, (void *)&fake_desc };
void neg_writable_literal(dispatch_queue_t q) { dispatch_async(q, AS_BLOCK(&writable_block)); }

// NEGATIVE: the address one word into a real global literal is not a block.
void neg_interior_address(dispatch_queue_t q) {
    dispatch_async(q, AS_BLOCK((char *)&mid_invoke_block - 0x18));
}

// NEGATIVE: the word where the flags belong is a pointer. On disk it is a
// chained bind whose addend, 16, sits in bits 24 to 31 of the low word, so
// read as plain bytes it has BLOCK_IS_GLOBAL (bit 28) set. At run time it
// is an address.
extern long block_anchor[];
struct PointerFlagsBlock { void *isa; void *flags; void *invoke; void *descriptor; };
const struct PointerFlagsBlock fixup_flags_block = {
    _NSConcreteGlobalBlock, (char *)block_anchor + 16, (void *)fake_invoke, (void *)&fake_desc };
void neg_flags_are_a_fixup(dispatch_queue_t q) { dispatch_async(q, AS_BLOCK(&fixup_flags_block)); }

// NEGATIVE: everything is right but the descriptor lives in writable data,
// so its size word is only what the program starts with.
struct FakeDesc mutable_desc = { 0, sizeof(struct FakeBlock) };
const struct FakeBlock mutable_desc_block = { _NSConcreteGlobalBlock, 0x50000000, 0, (void *)fake_invoke, (void *)&mutable_desc };
void neg_writable_descriptor(dispatch_queue_t q) { dispatch_async(q, AS_BLOCK(&mutable_desc_block)); }

// NEGATIVE: the isa binds libSystem's other block class. A literal that
// claims to be a stack block in static storage is not a global block.
const struct FakeBlock stack_class_block = { _NSConcreteStackBlock, 0x50000000, 0, (void *)fake_invoke, (void *)&fake_desc };
void neg_stack_class_isa(dispatch_queue_t q) { dispatch_async(q, AS_BLOCK(&stack_class_block)); }
