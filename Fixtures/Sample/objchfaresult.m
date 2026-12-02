// Sprint F08-b. A message that returns a struct of two doubles hands
// back its first member in d0 and its second in d1 (AAPCS64, a
// homogeneous floating-point aggregate; the ordinary objc_msgSend):
// `[self pointFrom:k].y` is `bl; fmov d0, d1`. d0 alone is one member,
// and x0 is no part of the result. The members read as the signature
// prints them, x0 and x1.
//
// Read only where the receiver's class is proven (self, or an ivar whose
// encoding names its class) and every implementation of the selector in
// the image returns that shape.
// Built at -O0 and -O1.
#import <Foundation/Foundation.h>

typedef struct { double x, y; } HRPoint;
typedef struct { float x, y; } HRSmall;            // s0 and s1
typedef struct { double x, y, z; } HRTriple;       // d0, d1 and d2
typedef struct { double d; long n; } HRMixed;      // d0 and x0

@interface HRBox : NSObject { @public HRBox *_peer; }
- (HRPoint)pointFrom:(long)k;
@end
@interface HROther : NSObject
@end

@implementation HRBox
- (HRPoint)pointFrom:(long)k { return (HRPoint){(double)k, 2.5}; }
- (HRSmall)smallFrom:(long)k { return (HRSmall){(float)k, 1.5f}; }
- (HRTriple)tripleFrom:(long)k { return (HRTriple){(double)k, 3.5, 4.5}; }
- (HRMixed)mixedFrom:(long)k { return (HRMixed){5.5, k}; }
// HROther returns a double for the same selector.
- (HRPoint)splitFrom:(long)k { return (HRPoint){6.5, (double)k}; }

// Returns pointFrom(k).y.
- (double)yOf:(long)k { return [self pointFrom:k].y; }
// Returns pointFrom(k).x * 3.
- (double)tripleX:(long)k { return [self pointFrom:k].x * 3; }
// Returns x + y of one send.
- (double)sum:(long)k { HRPoint p = [self pointFrom:k]; return p.x + p.y; }
// The receiver is an ivar declared HRBox *. Returns y - x.
- (double)peerSpread:(long)k { HRPoint p = [_peer pointFrom:k]; return p.y - p.x; }
// A tail send at -O1: this method's d0 is the send's first member.
- (double)tailX:(long)k { return [self pointFrom:k + 2].x; }

// Controls: none of these results is named.
- (double)anyY:(id)o at:(long)k { return [o pointFrom:k].y - 1; }
- (double)splitY:(long)k { return [self splitFrom:k].y - 2; }
- (float)smallY:(long)k { return [self smallFrom:k].y; }
- (double)tripleZ:(long)k { return [self tripleFrom:k].z; }
- (double)mixedD:(long)k { return [self mixedFrom:k].d + 7; }
// The whole point handed on: both registers pass through.
- (HRPoint)forward:(long)k { return [self pointFrom:k + 6]; }
@end

@implementation HROther
- (double)splitFrom:(long)k { return (double)k - 1; }
@end

// A subclass inherits pointFrom:, and its own class implements nothing
// by that name: not read.
@interface HRSub : HRBox
@end
@implementation HRSub
- (double)inheritedY:(long)k { return [self pointFrom:k].y - 12; }
@end
