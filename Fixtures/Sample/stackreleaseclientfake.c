// See stackreleaseclient.c: fakeStack's swift_initStackObject binds to
// libStackReleaseFake, not libswiftCore.
extern void *swift_initStackObject(void *metadata, void *buffer);
extern void swift_release(void *object);
extern void note3(void);
__attribute__((noinline)) void note3(void) { __asm__ volatile(""); }
void fakeStack(void *metadata) {
    char buffer[48];
    void *object = swift_initStackObject(metadata, buffer);
    swift_release(object);
    note3();
}
