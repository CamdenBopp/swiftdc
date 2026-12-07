// At -O0 Clang builds a stack block by storing its isa, flags, invoke,
// descriptor, and captured k into a frame object before passing its address.
typedef long (^LongBlock)(long);
extern void takeBlock(LongBlock);
#include <dispatch/dispatch.h>
extern void sink(long);
extern void touchBlock(void *);
extern void *_NSConcreteStackBlock[];
extern void *_NSConcreteGlobalBlock[];

struct RawBlock {
    void *isa;
    unsigned flags;
    unsigned reserved;
    void *invoke;
    void *descriptor;
    long capture;
};
struct RawDescriptor { unsigned long reserved; unsigned long size; };
static const struct RawDescriptor goodDescriptor = { 0, sizeof(struct RawBlock) };
static const struct RawDescriptor shortDescriptor = { 0, 8 };
static const struct RawDescriptor oversizedDescriptor = { 0, 128 };
static struct RawDescriptor writableDescriptor = { 0, sizeof(struct RawBlock) };
static void *fakeISA[4];
static volatile unsigned long invokeCount;
static void rawInvoke(void *block) { (void)block; ++invokeCount; }
#define PASS_RAW(queue, header) dispatch_async((queue), (dispatch_block_t)&(header))
#define BUILD_RAW(classValue, flagValue, invokeValue, descriptorValue) \
    struct RawBlock header; \
    header.isa = (classValue); \
    header.flags = (flagValue); \
    header.reserved = 0; \
    header.invoke = (invokeValue); \
    header.descriptor = (descriptorValue); \
    header.capture = 0

__attribute__((noinline)) void sendStackBlock(dispatch_queue_t queue, long k) {
    dispatch_async(queue, ^{ sink(k); });
}

// The following headers are inspected by the decompiler, never executed.
// A missing descriptor store cannot establish a complete block generation.
__attribute__((noinline)) void partialHeader(dispatch_queue_t queue) {
    struct RawBlock header;
    header.isa = _NSConcreteStackBlock;
    header.flags = 0x40000000;
    header.reserved = 0;
    header.invoke = (void *)rawInvoke;
    PASS_RAW(queue, header);
}

// An overlapping byte store invalidates the earlier invoke pointer.
__attribute__((noinline)) void overwrittenInvoke(dispatch_queue_t queue) {
    BUILD_RAW(_NSConcreteStackBlock, 0x40000000, (void *)rawInvoke, (void *)&goodDescriptor);
    ((volatile unsigned char *)&header)[17] = 0xff;
    PASS_RAW(queue, header);
}

// An unknown call can rewrite a header through the address it receives.
__attribute__((noinline)) void escapedHeader(dispatch_queue_t queue, long k) {
    dispatch_block_t block = ^{ sink(k); };
    touchBlock((void *)block);
    dispatch_async(queue, block);
}

__attribute__((noinline)) void wrongClass(dispatch_queue_t queue) {
    BUILD_RAW(fakeISA, 0x40000000, (void *)rawInvoke, (void *)&goodDescriptor);
    PASS_RAW(queue, header);
}
__attribute__((noinline)) void wrongRuntimeClass(dispatch_queue_t queue) {
    BUILD_RAW(_NSConcreteGlobalBlock, 0x40000000, (void *)rawInvoke, (void *)&goodDescriptor);
    PASS_RAW(queue, header);
}
__attribute__((noinline)) void wrongFlags(dispatch_queue_t queue) {
    BUILD_RAW(_NSConcreteStackBlock, 0x50000000, (void *)rawInvoke, (void *)&goodDescriptor);
    PASS_RAW(queue, header);
}
__attribute__((noinline)) void wrongReserved(dispatch_queue_t queue) {
    BUILD_RAW(_NSConcreteStackBlock, 0x40000000, (void *)rawInvoke, (void *)&goodDescriptor);
    header.reserved = 1;
    PASS_RAW(queue, header);
}
__attribute__((noinline)) void shortExtent(dispatch_queue_t queue) {
    BUILD_RAW(_NSConcreteStackBlock, 0x40000000, (void *)rawInvoke, (void *)&shortDescriptor);
    PASS_RAW(queue, header);
}
__attribute__((noinline)) void oversizedExtent(dispatch_queue_t queue) {
    BUILD_RAW(_NSConcreteStackBlock, 0x40000000, (void *)rawInvoke, (void *)&oversizedDescriptor);
    PASS_RAW(queue, header);
}
__attribute__((noinline)) void writableExtent(dispatch_queue_t queue) {
    BUILD_RAW(_NSConcreteStackBlock, 0x40000000, (void *)rawInvoke, (void *)&writableDescriptor);
    PASS_RAW(queue, header);
}
__attribute__((noinline)) void midInvoke(dispatch_queue_t queue) {
    BUILD_RAW(_NSConcreteStackBlock, 0x40000000, (void *)((char *)rawInvoke + 4),
        (void *)&goodDescriptor);
    PASS_RAW(queue, header);
}

__attribute__((noinline)) long stackBlock(long k) {
    LongBlock block = ^long(long x) { return k + x; };
    takeBlock(block);
    return block(7);
}

__attribute__((noinline)) void passUnprovenCallee(long k) {
    LongBlock block = ^long(long x) { return k + x; };
    takeBlock(block);
}
