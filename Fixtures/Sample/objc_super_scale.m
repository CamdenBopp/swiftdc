// A bound Super2 send takes a frame {self, current class} header and
// leaves one double in v0 for CSScaleBase.scale before this caller adds 1.0.
// The other two callers exercise an aggregate return and an unindexed base.
#import <Foundation/Foundation.h>
@interface CSScaleBase : NSObject
- (double)scale;
@end
@implementation CSScaleBase
- (double)scale { return 4.5; }
@end
@interface CSScaleChild : CSScaleBase
- (double)fromSuper;
@end
@implementation CSScaleChild
- (double)fromSuper { double x = [super scale]; return x + 1.0; }
@end

// Same selector, but the actual superclass returns two doubles. v0 is only
// one field of the result and must not stand for the whole send.
@interface CSScaleAggregateBase : NSObject
- (NSSize)scale;
@end
@implementation CSScaleAggregateBase
- (NSSize)scale { return NSMakeSize(4.5, 2.0); }
@end
@interface CSScaleAggregateChild : CSScaleAggregateBase
- (double)fromAggregateSuper;
@end
@implementation CSScaleAggregateChild
- (double)fromAggregateSuper { NSSize size = [super scale]; return size.width + 1.0; }
@end

// The caller has a header declaration but this image has no implementation
// of NSObject's scale. An unindexed external superclass cannot prove v0's
// source-level result. This method is never invoked by the fixture oracle.
@interface NSObject (CSScaleExternalDeclaration)
- (double)scale;
@end
@interface CSScaleExternalChild : NSObject
- (double)fromExternalSuper;
@end
@implementation CSScaleExternalChild
- (double)fromExternalSuper { return [super scale] + 1.0; }
@end
