// A message whose selector the receiver's class inherits. The compiler
// passes the arguments as the declaration it found says, and that
// declaration is the superclass's: `-[ISBase take:tail:]` takes a double
// and a long, so a send to an ISSub puts 2.5 in d0 and 17 in x2. The
// receiver's class is known where it is `self` or a typed ivar.
#import <Foundation/Foundation.h>

static double sinkD;
static long sinkN;

@interface ISBase : NSObject
- (void)take:(double)x tail:(long)n;
+ (void)classTake:(double)x tail:(long)n;
@end
@implementation ISBase
- (void)take:(double)x tail:(long)n { sinkD = x; sinkN = n; }
+ (void)classTake:(double)x tail:(long)n { sinkD = x; sinkN = n + 1; }
@end

// Inherits take:tail: and declares nothing of its own for it.
@interface ISSub : ISBase
- (void)run;
+ (void)classRun;
@end
@implementation ISSub
// [self take:2.5 tail:17]
- (void)run { [self take:2.5 tail:17]; }
// The class side inherits too: [self classTake:3.5 tail:19]
+ (void)classRun { [self classTake:3.5 tail:19]; }
@end

// Two levels down: ISLeaf : ISSub : ISBase.
@interface ISLeaf : ISSub
- (void)leafRun;
@end
@implementation ISLeaf
// [self take:4.5 tail:23]
- (void)leafRun { [self take:4.5 tail:23]; }
@end

// A typed ivar: the receiver is an ISSub by its encoding.
@interface ISHolder : NSObject {
    ISSub *_sub;
}
- (void)holderRun;
@end
@implementation ISHolder
// [_sub take:5.5 tail:29]
- (void)holderRun { [_sub take:5.5 tail:29]; }
@end

// No relation to ISBase: that the selector is declared somewhere says
// nothing about what this class's own instance takes. Declined.
@interface ISOther : NSObject
- (void)otherRun;
@end
@implementation ISOther
- (void)otherRun { [(id)self take:6.5 tail:31]; }
@end

// The instance send of a selector only the class side declares.
// Declined: the class method is no declaration for an instance.
@interface ISSide : ISBase
- (void)sideRun;
@end
@implementation ISSide
- (void)sideRun { [(id)self classTake:7.5 tail:37]; }
@end

// A superclass in another image ends the walk: NSObject declares no
// take:tail: that is indexed here. Covered by ISOther above.
