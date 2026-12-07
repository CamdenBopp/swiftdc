#include <dispatch/dispatch.h>
extern void *_NSConcreteStackBlock[];
struct RawBlock { void *isa; unsigned flags, reserved; void *invoke, *descriptor; long capture; };
struct RawDescriptor { unsigned long reserved, size; };
static const struct RawDescriptor descriptor = { 0, sizeof(struct RawBlock) };
static void invoke(void *block) { (void)block; }

// The symbol name matches libSystem's, but its binding is to our fake dylib.
void otherLibrary(dispatch_queue_t queue) {
    struct RawBlock block;
    block.isa = _NSConcreteStackBlock;
    block.flags = 0x40000000;
    block.reserved = 0;
    block.invoke = (void *)invoke;
    block.descriptor = (void *)&descriptor;
    block.capture = 0;
    dispatch_async(queue, (dispatch_block_t)&block);
}
