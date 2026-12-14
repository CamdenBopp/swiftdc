// Calls the stack-object runtime entry point from C, so the retain and
// the two releases around it are fixed.
//
// TRUE:
//   coreStack(m): libswiftCore's swift_initStackObject, then a retain and
//     two releases of its result, then note(3). Each release can be the
//     last: both are statements; the retain is bookkeeping.
//   coreHeap(m): libswiftCore's swift_allocObject, then a release: a heap
//     object proves nothing about its last release, hidden.
//   fakeStack(m): the same through libStackReleaseFake's function of that
//     name, which is no stack object: its release stays hidden.
extern void *swift_initStackObject(void *metadata, void *buffer);
extern void *swift_retain(void *object);
extern void swift_release(void *object);
extern void *swift_allocObject(void *metadata, unsigned long size, unsigned long alignMask);
extern void note3(void);

__attribute__((noinline)) void note3(void) { __asm__ volatile(""); }

void coreStack(void *metadata) {
    char buffer[48];
    void *object = swift_initStackObject(metadata, buffer);
    swift_retain(object);
    swift_release(object);
    swift_release(object);
    note3();
}

void coreHeap(void *metadata) {
    void *object = swift_allocObject(metadata, 32, 7);
    swift_release(object);
    note3();
}
