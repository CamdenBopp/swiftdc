// Sprint F08-a. A message that returns a struct of two 64-bit integers
// hands back its first member in x0 and its second in x1 (AAPCS64, the
// ordinary objc_msgSend): `[self pairFrom:x].b - 5` is `bl; sub x0, x1,
// #5`. Neither register is the struct. A method's type encoding gives
// the members' types and order, `{?=qq}`, never their names, so they
// read as the signature prints them: x0 and x1.
//
// The result is read only where the receiver's class is proven (self,
// or an ivar whose encoding names its class) and every implementation
// of the selector in the image returns that shape.
// Built at -O0 and -O1.
#import <Foundation/Foundation.h>

typedef struct { long a, b; } PRPair;
typedef struct { unsigned long lo; long hi; } PRWide;
typedef struct { long a, b, c; } PRTriple;         // 24 bytes: through x8
typedef struct { long n; double d; } PRMixed;      // x0 and d0
typedef struct { int lo, hi; } PRHalves;           // both in x0
typedef struct { double x, y; } PRPoint;           // d0 and d1
typedef struct { PRPair inner; } PRNested;         // same words, other names
typedef struct { long n; void *p; } PRTagged;      // an integer and a pointer

@interface PRBox : NSObject { @public PRBox *_peer; }
@end
@interface PROther : NSObject
@end
@interface PRBox ()
- (PRPair)pairFrom:(long)x;
@end

@implementation PRBox
- (PRPair)pairFrom:(long)x { return (PRPair){x + 1, x * 3}; }
- (PRWide)wideFrom:(long)x { return (PRWide){(unsigned long)x >> 2, x - 9}; }
- (PRTriple)tripleFrom:(long)x { return (PRTriple){x, x + 1, x + 2}; }
- (PRMixed)mixedFrom:(long)x { return (PRMixed){x, 2.5}; }
- (PRHalves)halvesFrom:(long)x { return (PRHalves){(int)x, 7}; }
- (PRPoint)pointFrom:(long)x { return (PRPoint){(double)x, 1.5}; }
- (PRNested)nestedFrom:(long)x { return (PRNested){{x, x + 4}}; }
- (PRTagged)taggedFrom:(long)x { return (PRTagged){x, (void *)0}; }
// PROther returns a long for the same selector.
- (PRPair)splitFrom:(long)x { return (PRPair){x, x + 8}; }

// Returns pairFrom(x).b - 5.
- (long)second:(long)x { return [self pairFrom:x].b - 5; }
// Returns pairFrom(x).a ^ 3.
- (long)first:(long)x { return [self pairFrom:x].a ^ 3; }
// Returns a + b of one send.
- (long)sum:(long)x { PRPair p = [self pairFrom:x]; return p.a + p.b; }
// The receiver is an ivar declared PRBox *. Returns b - a.
- (long)peerSpread:(long)x { PRPair p = [_peer pairFrom:x]; return p.b - p.a; }
// A tail send at -O1: this method's x0 is the send's first member.
- (long)tailFirst:(long)x { return [self pairFrom:x + 2].a; }
// The whole pair handed on: both registers pass through.
- (PRPair)forward:(long)x { return [self pairFrom:x + 6]; }
// An unsigned first member. Returns hi + 11.
- (long)wideHigh:(long)x { return [self wideFrom:x].hi + 11; }

// Controls: none of these results is named.
// The receiver is an id: no declaration is proven.
- (long)anySecond:(id)o at:(long)x { return [o pairFrom:x].b - 6; }
// Two implementations of splitFrom: disagree.
- (long)splitSecond:(long)x { return [self splitFrom:x].b - 7; }
- (long)tripleThird:(long)x { return [self tripleFrom:x].c + 1; }
- (long)mixedCount:(long)x { return [self mixedFrom:x].n + 2; }
- (long)halvesHigh:(long)x { return [self halvesFrom:x].hi + 3; }
- (long)nestedSecond:(long)x { return [self nestedFrom:x].inner.b + 4; }
- (long)taggedCount:(long)x { return [self taggedFrom:x].n + 5; }
- (double)pointY:(long)x { return [self pointFrom:x].y; }
@end

@implementation PROther
- (long)splitFrom:(long)x { return x - 1; }
@end

// A subclass inherits pairFrom:. Its own class implements nothing by
// that name, so the send is not read: a superclass outside the image
// would look the same. Returns b - 12.
@interface PRSub : PRBox
@end
@implementation PRSub
- (long)inheritedSecond:(long)x { return [self pairFrom:x].b - 12; }
@end
