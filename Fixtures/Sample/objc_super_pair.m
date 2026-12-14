// Super sends whose objc_super pair is or is not `super` (sprint #128,
// F07-c). objc_msgSendSuper searches from pair.super_class;
// objc_msgSendSuper2 from pair.super_class->superclass, and clang's
// `super` passes {self, the method's own class from __objc_superrefs}.
// Only that pair is `[super sel]`; any other renders as the runtime call.
#import <Foundation/Foundation.h>
#import <objc/message.h>

extern id objc_msgSendSuper2(struct objc_super *, SEL, ...);
struct objc_super storedPair;

@interface PairRoot : NSObject
- (long)mark;
- (void)ping;
+ (long)kind;
@end
@implementation PairRoot
- (long)mark { return 41; }
- (void)ping { NSLog(@"root"); }
+ (long)kind { return 42; }
@end

@interface PairBase : PairRoot
@end
@implementation PairBase
- (long)mark { return 43; }
- (void)ping { NSLog(@"base"); }
+ (long)kind { return 44; }
@end

@interface PairSub : PairBase
@end
@implementation PairSub
- (long)mark { return 45; }
- (void)ping { NSLog(@"sub"); }
// TRUE: [super ping] as a statement, PairBase's.
- (void)pingUp { [super ping]; }
// TRUE: legacy {self, PairSub} runs PairSub's own -ping: no super send.
- (void)pingOwn {
    struct objc_super s = { self, [PairSub class] };
    ((void (*)(struct objc_super *, SEL))objc_msgSendSuper)(&s, @selector(ping));
}
// TRUE: a branch on [super mark] (PairBase's, 43).
- (void)testUp { if ([super mark] > 44) NSLog(@"up"); }
// TRUE: a branch on legacy {self, PairSub}'s -mark, PairSub's own (45).
- (void)testOwn {
    struct objc_super s = { self, [PairSub class] };
    if (((long (*)(struct objc_super *, SEL))objc_msgSendSuper)(&s, @selector(mark)) > 46) NSLog(@"own");
}
// TRUE: a pair in a global, a tail send; its contents are unknown here.
- (long)globalPair {
    return ((long (*)(struct objc_super *, SEL))objc_msgSendSuper)(&storedPair, @selector(mark));
}
+ (long)kind { return 46; }
// TRUE: [super mark], PairBase's: 43. Super2 {self, superref PairSub}.
- (long)plain { return [super mark] + 1; }
// TRUE: [super kind] from a class method, PairBase's: 44.
+ (long)classPlain { return [super kind] + 2; }
// TRUE: legacy {self, PairSub} searches from PairSub: its own -mark, 45.
- (long)legacyOwn {
    struct objc_super s = { self, [PairSub class] };
    return ((long (*)(struct objc_super *, SEL))objc_msgSendSuper)(&s, @selector(mark)) + 3;
}
// TRUE: Super2 {self, PairBase} searches from PairRoot: 41.
- (long)modernGrand {
    struct objc_super s = { self, [PairBase class] };
    return ((long (*)(struct objc_super *, SEL))objc_msgSendSuper2)(&s, @selector(mark)) + 4;
}
// TRUE: legacy {other, PairRoot}: PairRoot's -mark sent to other, not self.
- (long)legacyOther:(id)other {
    struct objc_super s = { other, [PairRoot class] };
    return ((long (*)(struct objc_super *, SEL))objc_msgSendSuper)(&s, @selector(mark)) + 5;
}
@end

// TRUE: no method and no self; the pair is the two arguments.
long pairFunction(id object, Class cls) {
    struct objc_super s = { object, cls };
    return ((long (*)(struct objc_super *, SEL))objc_msgSendSuper)(&s, @selector(mark)) + 6;
}
