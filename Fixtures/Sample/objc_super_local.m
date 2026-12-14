// Sprints #120 (F07-a) and #124 (F07-b): `self = [super init]` adoption at
// -O0 under ARC, where the result of objc_msgSendSuper2 is stored to the
// frame's `self` local, reloaded, tested, used for an own-ivar store and
// returned through objc_storeStrong(&self, nil) cleanup.
//
// Build (each level checked):
//   for o in O0 O1 O2 Os; do
//     xcrun clang -fobjc-arc    -$o -dynamiclib -framework Foundation repro.m -o libRepro.$o.dylib
//     xcrun clang -fno-objc-arc -$o -dynamiclib -framework Foundation repro.m -o libReproMRC.$o.dylib
//   done
// Shows at -O0 only (ARC and non-ARC). -O1, -O2 and -Os already adopt
// initWithX:, initWithN: and initViaLocal:, and decline every control.
//
// TRUE behaviour of each method is in the comment above it.
#import <Foundation/Foundation.h>

__attribute__((noinline)) static void consume(id value) { NSLog(@"%@", value); }

@interface SIBase : NSObject
- (instancetype)initWithX:(long)x;
@end
@implementation SIBase
- (instancetype)initWithX:(long)x { return [super init]; }
@end

@interface SISub : SIBase {
    long _x;
    id _obj;
    id _other;
}
@end

__attribute__((noinline)) static SISub *freshSub(void) { return [SISub alloc]; }

@implementation SISub

// POSITIVE. self = [super init]; returns the replacement (or nil).
- (instancetype)init {
    self = [super init];
    return self;
}

// POSITIVE. self = [super initWithX:x]; replacement's _x = x; returns it.
- (instancetype)initWithX:(long)x {
    self = [super initWithX:x];
    if (self) {
        _x = x;
    }
    return self;
}

// POSITIVE, the sprint card's shape: a NULLARY super send, then an own
// scalar ivar. self = [super init]; replacement's _x = n; returns it.
- (instancetype)initWithN:(long)n {
    self = [super init];
    if (self) {
        _x = n;
    }
    return self;
}

// POSITIVE, strong ivar: the ivar store is objc_storeStrong(&self->_obj, o)
// with self reloaded from the frame local. Returns the replacement.
- (instancetype)initWithObj:(id)o {
    self = [super init];
    if (self) {
        _obj = o;
    }
    return self;
}

// POSITIVE through a strong local: the super result is first stored in a
// separate __strong local (objc_storeStrong at -O0 only for the later
// assignment), then assigned to self.
- (instancetype)initViaLocal:(long)x {
    id tmp = [super initWithX:x];
    self = tmp;
    if (self) {
        _x = x;
    }
    return self;
}

// CONTROL. Non-init super send; its result is NOT self. self unchanged.
- (instancetype)initDescribing {
    consume([super description]);
    return self;
}

// CONTROL. The super result is adopted, but a DIFFERENT object is returned.
- (id)initReturningOther:(id)o {
    self = [super init];
    if (self) {
        _x = 1;
    }
    return o;
}

// CONTROL. self is assigned from a NON-super send.
- (instancetype)initDelegating {
    self = [self initWithX:0];
    if (self) {
        _x = 7;
    }
    return self;
}

// CONTROL. The local holding the super result is overwritten between the
// store and the reload: the object whose _x is written and that is returned
// is `o`, not the super result.
- (id)initOverwritten:(id)o {
    id tmp = [super init];
    consume(tmp);
    tmp = o;
    self = tmp;
    if (self) {
        _x = 3;
    }
    return self;
}

// CONTROL. A different call result replaces the super result in the self
// local before the ivar write and return. The super send was not adopted.
- (instancetype)initReplacedByCall {
    id tmp = [super init];
    tmp = freshSub();
    self = tmp;
    if (self) {
        _x = 5;
    }
    return self;
}

// CONTROL. Another call's result is stored over the self local and read
// back before the super result is. That reload delivers `alias` (the
// original receiver, through an opaque call), not the super result, so it
// is no evidence for adoption. consume() gets the ORIGINAL receiver.
static id __attribute__((noinline)) passthrough(id value) { consume(value); return value; }
- (instancetype)initAliased {
    id alias = passthrough(self);
    id result = [super init];
    self = alias;
    consume(self);
    self = result;
    return self;
}

// CONTROL. On one path the self local still holds the ORIGINAL receiver
// when it is read: consume() gets the replacement if `c`, else the original.
- (instancetype)initMaybe:(BOOL)c {
    id result = [super init];
    if (c) {
        self = result;
    }
    consume(self);
    self = result;
    return self;
}

// CONTROL. The address of the self local escapes to an opaque call before
// the reload; the callee may replace it.
static void __attribute__((noinline)) touch(__strong id *slot) { consume(*slot); }
- (instancetype)initEscaping:(long)x {
    self = [super initWithX:x];
    touch(&self);
    if (self) {
        _x = x;
    }
    return self;
}

// CONTROL. The original receiver stays observable after adoption.
- (instancetype)initKeeping:(long)x {
    id original = self;
    self = [super initWithX:x];
    if (self) {
        _x = x;
        consume(original);
    }
    return self;
}
@end
