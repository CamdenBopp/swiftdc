@interface DLForeignReceiver
- (void)take:(id)value;
@end
extern char dlFakeDoubleClass __asm("_OBJC_CLASS_$_NSConstantDoubleNumber");
struct DLForeignRecord { void *isa; double value; };
__attribute__((section("__DATA_CONST,__objc_doubleobj"), used, aligned(8)))
static const struct DLForeignRecord dlForeignRecord = { &dlFakeDoubleClass, 3.5 };
__attribute__((noinline)) void dlForeignPass(DLForeignReceiver *sink) {
    [sink take:(__bridge id)&dlForeignRecord];
}
