// Class-method super searches through metaclasses (sprint #132, F07-d).
// clang's `super` in a class method passes {self, the metaclass from
// __objc_superrefs}; objc_msgSendSuper2 searches from its superclass,
// MetaBase's metaclass. build.sh patches two copies of the sends:
// +[MetaSub swappedClass] loads MetaSub's class superref where clang
// loaded the metaclass's, and -[MetaSub swappedInstance] the
// metaclass's where clang loaded the class's. Neither is a super send.
#import <objc/NSObject.h>

@interface MetaBase : NSObject
+ (long)tag;
- (long)tag;
@end
@implementation MetaBase
+ (long)tag { return 61; }
- (long)tag { return 62; }
@end

@interface MetaSub : MetaBase
@end
@implementation MetaSub
+ (long)tag { return 63; }
- (long)tag { return 64; }
// TRUE: [super tag] from a class method, MetaBase's +tag: 61 + 1.
+ (long)viaSuper { return [super tag] + 1; }
// TRUE: [super tag] from an instance method, MetaBase's -tag: 62 + 2.
- (long)viaSuper { return [super tag] + 2; }
// Patched: {self, MetaSub} with self a class object searches MetaBase's
// instance methods for +swappedClass's receiver, no super send.
+ (long)swappedClass { return [super tag] + 3; }
// Patched: {self, MetaSub's metaclass} searches MetaBase's class
// methods for an instance, no super send.
- (long)swappedInstance { return [super tag] + 4; }
@end
