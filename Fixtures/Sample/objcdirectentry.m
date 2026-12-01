// Direct Objective-C methods no call in the image reaches (-O0 and -O1),
// beside ordinary implementations that carry a method's symbol name.
//
// A direct method (objc_direct) takes no _cmd: self in x0, its first
// keyword argument in x1. An ordinary IMP takes _cmd in x1 and its first
// argument in x2. Neither kind below is in a method list, and nothing
// branches to any of them, so how each is reached does not tell them
// apart. Its entry does: a direct method is called without objc_msgSend,
// so clang opens it with the nil test the runtime would have made,
// `if (self == nil) return 0` (`cbz x0, <ret>` at -O1; a spill, a reload
// and `cbnz x8` at -O0).
//
// Each body's true behaviour is its source. The `late` functions are
// ordinary IMPs installed with class_addMethod; each nil path of theirs
// is not the direct prologue, for the reason its comment gives.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

long objcdirectentry_seen;
void objcdirectentry_record(long value);

@interface DEBox : NSObject { long _v; }
- (long)listed:(long)a of:(long)b;
- (void)note:(long)a;
- (long)relay:(long)a to:(long)b __attribute__((objc_direct));
- (void)poke:(long)a __attribute__((objc_direct));
- (long)second:(long)a of:(long)b __attribute__((objc_direct));
- (double)half:(long)a __attribute__((objc_direct));
- (void)ignore:(long)a __attribute__((objc_direct));
@end

@implementation DEBox
// Listed: b - a.
- (long)listed:(long)a of:(long)b { return b - a; }
// Listed: records a.
- (void)note:(long)a { objcdirectentry_record(a); }
// Direct: sends listed:b of:a, its arguments swapped.
- (long)relay:(long)a to:(long)b { return [self listed:b of:a]; }
// Direct, no result: sends note:a.
- (void)poke:(long)a { [self note:a]; }
// Direct and branchless at -O1 (`cmp x0, #0; csel x0, xzr, x2, eq`):
// returns b.
- (long)second:(long)a of:(long)b { return b; }
// Direct with a floating-point result: the listed difference of a and a
// + 1, halved.
- (double)half:(long)a { return [self listed:a of:a + 1] / 2.0; }
// Direct and empty: at -O1 only `ret` is left, which tests nothing.
- (void)ignore:(long)a { }
@end

__attribute__((noinline)) void objcdirectentry_record(long value) { NSLog(@"%ld", value); }

// No test of self at all: sends listed:a of:b.
long de_plain(DEBox *self, SEL _cmd, long a, long b) __asm__("-[DEBox latePlain:of:]");
__attribute__((noinline)) long de_plain(DEBox *self, SEL _cmd, long a, long b) { return [self listed:a of:b]; }

// Tests its argument, not self: 0 for a == 0, otherwise listed:a of:b.
long de_arg(DEBox *self, SEL _cmd, long a, long b) __asm__("-[DEBox lateArgument:of:]");
__attribute__((noinline)) long de_arg(DEBox *self, SEL _cmd, long a, long b) {
    if (a == 0) return 0;
    return [self listed:a of:b];
}

// Tests self and returns 7 for nil, not zero.
long de_seven(DEBox *self, SEL _cmd, long a, long b) __asm__("-[DEBox lateSeven:of:]");
__attribute__((noinline)) long de_seven(DEBox *self, SEL _cmd, long a, long b) {
    if (self == nil) return 7;
    return [self listed:a of:b];
}

// Tests self and calls on the nil path before returning 0.
long de_call(DEBox *self, SEL _cmd, long a, long b) __asm__("-[DEBox lateCall:of:]");
__attribute__((noinline)) long de_call(DEBox *self, SEL _cmd, long a, long b) {
    if (self == nil) { objcdirectentry_record(a); return 0; }
    return [self listed:a of:b];
}

// Tests self and writes a global on the nil path before returning 0.
long de_store(DEBox *self, SEL _cmd, long a, long b) __asm__("-[DEBox lateStore:of:]");
__attribute__((noinline)) long de_store(DEBox *self, SEL _cmd, long a, long b) {
    if (self == nil) { objcdirectentry_seen = a; return 0; }
    return [self listed:a of:b];
}

// Returns 0 for nil only when a is zero too: the nil path meets a test
// of a value nothing knows.
long de_both(DEBox *self, SEL _cmd, long a, long b) __asm__("-[DEBox lateBoth:of:]");
__attribute__((noinline)) long de_both(DEBox *self, SEL _cmd, long a, long b) {
    if (self == nil && a == 0) return 0;
    return [self listed:a of:b];
}

// On NSObject, a class another image defines, with the direct prologue's
// own nil test. No direct method is declared on a class its image does
// not define: this is a late category IMP, and takes _cmd.
long de_foreign(DEBox *self, SEL _cmd, long a, long b) __asm__("-[NSObject deForeign:of:]");
__attribute__((noinline)) long de_foreign(DEBox *self, SEL _cmd, long a, long b) {
    if (self == nil) return 0;
    return [self listed:a of:b];
}

__attribute__((constructor)) static void objcdirectentry_install(void) {
    Class box = [DEBox class];
    class_addMethod(box, sel_registerName("latePlain:of:"), (IMP)de_plain, "q@:qq");
    class_addMethod(box, sel_registerName("lateArgument:of:"), (IMP)de_arg, "q@:qq");
    class_addMethod(box, sel_registerName("lateSeven:of:"), (IMP)de_seven, "q@:qq");
    class_addMethod(box, sel_registerName("lateCall:of:"), (IMP)de_call, "q@:qq");
    class_addMethod(box, sel_registerName("lateStore:of:"), (IMP)de_store, "q@:qq");
    class_addMethod(box, sel_registerName("lateBoth:of:"), (IMP)de_both, "q@:qq");
    class_addMethod([NSObject class], sel_registerName("deForeign:of:"), (IMP)de_foreign, "q@:qq");
}
