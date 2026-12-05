// Sprints F08-e (#245) and the dropped send. A message that returns a
// struct of two 64-bit integers hands back member 0 in x0 and member 1
// in x1 (AAPCS64, plain objc_msgSend). A caller that hands the whole
// pair on does nothing to either register:
//   -O0:       bl objc_msgSend$pairFrom:; stur x0/x1 to a slot; ldur x0/x1; ret
//   -O1, -Os:  add x2, x2, #6; b objc_msgSend$pairFrom:
// A store of the pair is `stp x0, x1, [obj, #off]`: member 0 at off,
// member 1 at off + 8.
//
// dropThenOne: is `bl objc_msgSend$pairFrom:` then `b
// objc_msgSend$oneFrom:` at -O1 and -Os. A selector stub loads x1
// itself, so the second member the first send left in x1 is no argument
// of the second, and both sends run.
//
// Each method's comment states its true behaviour. Built at -O0, -O1
// and -Os.
#import <Foundation/Foundation.h>
#import <objc/message.h>

typedef struct { long a, b; } FWPair;
typedef struct { long a, b, c; } FWTriple;   // 24 bytes: through x8
typedef struct { double x, y; } FWPoint;     // d0 and d1
typedef struct { long n; void *p; } FWTagged; // 16 bytes, not two longs

void fwConsume(FWPair *p);
__attribute__((noinline)) long fwTwo(long a, long b) { return a * 7 + b; }

@interface FWBox : NSObject { @public FWBox *_peer; FWPair _kept; long _tail; FWTagged _tagged; FWPair _again; }
@end
@interface FWOther : NSObject
@end
@interface FWBox ()
- (FWPair)pairFrom:(long)x;
@end

@implementation FWBox
- (FWPair)pairFrom:(long)x { return (FWPair){x + 1, x * 3}; }
- (long)oneFrom:(long)x { return x * 5; }
- (FWTriple)tripleFrom:(long)x { return (FWTriple){x, x + 1, x + 2}; }
- (FWPoint)pointFrom:(long)x { return (FWPoint){(double)x, 1.5}; }
// FWOther returns a long for the same selector.
- (FWPair)splitFrom:(long)x { return (FWPair){x, x + 8}; }

// (1) The whole pair handed on. TRUE: return [self pairFrom:x + 6].
- (FWPair)forward:(long)x { return [self pairFrom:x + 6]; }
// The receiver is an ivar declared FWBox *. TRUE: return [_peer pairFrom:x].
- (FWPair)forwardPeer:(long)x { return [_peer pairFrom:x]; }
// A call sits between the send and the return, so no level tail-sends.
- (FWPair)forwardAfter:(long)x { FWPair p = [self pairFrom:x]; fwConsume(0); return p; }

// (2) The whole pair stored. TRUE: self->_kept = [self pairFrom:x].
- (void)keep:(long)x { _kept = [self pairFrom:x]; }
// TRUE: *out = [self pairFrom:x].
- (void)keep:(long)x into:(FWPair *)out { *out = [self pairFrom:x]; }
// Into an element of an array of pairs. TRUE: out[i] = [self pairFrom:x].
- (void)keep:(long)x at:(long)i into:(FWPair *)out { out[i] = [self pairFrom:x]; }
// The second element. TRUE: out[1] = [self pairFrom:x], 16 bytes at out + 16.
- (void)keep:(long)x second:(FWPair *)out { out[1] = [self pairFrom:x]; }
// Through a pointer, crossed and with one member changed. TRUE: {b, a}; {a, b + 1}.
- (void)keepCrossed:(long)x into:(FWPair *)out { FWPair p = [self pairFrom:x]; *out = (FWPair){p.b, p.a}; }
- (void)keepBumped:(long)x into:(FWPair *)out { FWPair p = [self pairFrom:x]; p.b += 1; *out = p; }
// One member through a pointer. TRUE: *out = pairFrom(x).b.
- (void)keepTail:(long)x into:(long *)out { *out = [self pairFrom:x].b; }
// A local struct whose address escapes. TRUE: p = [self pairFrom:x]; fwConsume(&p).
- (void)local:(long)x { FWPair p = [self pairFrom:x]; fwConsume(&p); }

// A local struct handed to a method by address. TRUE: p = [self pairFrom:x]; [self take:&p].
- (void)localSend:(long)x { FWPair p = [self pairFrom:x]; [self take:&p]; }
// A different pair is materialized after the send. Neither the crossed
// members nor a changed member are the whole result of pairFrom:.
- (void)localCrossed:(long)x { FWPair p = [self pairFrom:x]; FWPair q = {p.b, p.a}; [self take:&q]; }
- (void)localBumped:(long)x { FWPair p = [self pairFrom:x]; p.b += 1; [self take:&p]; }
// An ivar is written between the pair's store and the send that takes
// its address. TRUE: p = [self pairFrom:x]; _tail = x; [self take:&p]. The
// local rule looks no further than the first write, so it declines.
- (void)localStoreBetween:(long)x { FWPair p = [self pairFrom:x]; _tail = x; [self take:&p]; }
// Another send sits between the pair's store and the send that takes its
// address. TRUE: p = [self pairFrom:x]; [self oneFrom:x]; [self take:&p].
// Only the very next call is looked at, so the local rule declines.
- (void)localLater:(long)x { FWPair p = [self pairFrom:x]; [self oneFrom:x]; [self take:&p]; }
// The next send receives `other`, not the pair just returned. The later C
// call keeps that result local live, so the two frame addresses differ.
- (void)localOther:(long)x {
    FWPair other = {7, 8};
    FWPair p = [self pairFrom:x];
    [self take:&other];
    fwConsume(&p);
}
// The whole pair is materialized on only one CFG path. The straight-line
// local rule must decline until it proves the binding's scope at a join.
- (void)localBranch:(long)x flag:(BOOL)flag {
    if (flag) {
        FWPair p = [self pairFrom:x];
        [self take:&p];
    } else {
        [self oneFrom:x];
    }
}
- (void)take:(FWPair *)p { p->a = 0; }
// The pair handed on by value: x2 and x3. TRUE: [self takePair:[self pairFrom:x]].
- (void)passOn:(long)x { [self takePair:[self pairFrom:x]]; }
- (void)takePair:(FWPair)p { _tail = p.a; }
// Stored twice. TRUE: both fields hold one send's result.
- (void)keepTwice:(long)x { FWPair p = [self pairFrom:x]; _kept = p; _again = p; }
// Stored, then returned. TRUE: _kept = p; return p.
- (FWPair)keepAndReturn:(long)x { FWPair p = [self pairFrom:x]; _kept = p; return p; }

// Controls: none may print the whole send as the value.
// The same 16 bytes into a field that is not two longs.
- (void)keepTagged:(long)x { FWPair p = [self pairFrom:x]; __builtin_memcpy(&_tagged, &p, 16); }
// Two doubles copied bit for bit into the two-long field: d0 and d1, no
// pair of integer words. TRUE: the bits of pointFrom(x).
- (void)keepPointBits:(long)x { FWPoint p = [self pointFrom:x]; __builtin_memcpy(&_kept, &p, 16); }
// A pair send whose result is dropped, then a long send. TRUE: both sends run.
- (long)dropThenOne:(long)x { [self pairFrom:x]; return [self oneFrom:x]; }
// A send's result as the second argument of a C call, and as the
// argument of another send. TRUE: one statement each, the send nested.
- (long)nestedInCall:(long)x { return fwTwo(x, [self oneFrom:x]); }
- (long)twice:(long)x { return [self oneFrom:[self oneFrom:x]]; }
// One member is changed first. TRUE: {a, b + 1}.
- (FWPair)bumped:(long)x { FWPair p = [self pairFrom:x]; p.b += 1; return p; }
// The members cross. TRUE: {b, a}.
- (FWPair)crossed:(long)x { FWPair p = [self pairFrom:x]; return (FWPair){p.b, p.a}; }
// One member twice. TRUE: {b, b} and {a, a}.
- (FWPair)doubledSecond:(long)x { FWPair p = [self pairFrom:x]; return (FWPair){p.b, p.b}; }
- (FWPair)doubledFirst:(long)x { FWPair p = [self pairFrom:x]; return (FWPair){p.a, p.a}; }
// A two-double send called as if it returned two longs: x0 and x1 are
// whatever pointFrom: left. TRUE: not the send's value.
- (FWPair)miscast:(long)x { return ((FWPair (*)(id, SEL, long))objc_msgSend)(self, @selector(pointFrom:), x); }
// Members of two different sends. TRUE: {pairFrom(x).a, pairFrom(x + 1).b}.
- (FWPair)mixed:(long)x { FWPair p = [self pairFrom:x], q = [self pairFrom:x + 1]; return (FWPair){p.a, q.b}; }
// Stored crossed. TRUE: _kept = {b, a}.
- (void)keepCrossed:(long)x { FWPair p = [self pairFrom:x]; _kept = (FWPair){p.b, p.a}; }
// One member changed before the store. TRUE: _kept = {a, b + 1}.
- (void)keepBumped:(long)x { FWPair p = [self pairFrom:x]; p.b += 1; _kept = p; }
// Only one member stored. TRUE: _tail = pairFrom(x).b.
- (void)keepTail:(long)x { _tail = [self pairFrom:x].b; }
// A long handed on (already right today).
- (long)forwardOne:(long)x { return [self oneFrom:x + 6]; }
// Two doubles: d0 and d1.
- (FWPoint)forwardPoint:(long)x { return [self pointFrom:x + 6]; }
// Three words: through x8.
- (FWTriple)forwardTriple:(long)x { return [self tripleFrom:x + 6]; }
// An id receiver: no declaration is proven.
- (FWPair)forwardAny:(id)o at:(long)x { return [o pairFrom:x + 6]; }
// Two implementations of splitFrom: disagree.
- (FWPair)forwardSplit:(long)x { return [self splitFrom:x + 6]; }
// This method returns a long; the send returns a pair (F08-a: `.x0`).
- (long)tailFirst:(long)x { return [self pairFrom:x + 2].a; }
@end

@implementation FWOther
- (long)splitFrom:(long)x { return x - 1; }
@end

// A subclass inherits pairFrom:. Not proven.
@interface FWSub : FWBox
@end
@implementation FWSub
- (FWPair)forwardInherited:(long)x { return [self pairFrom:x + 6]; }
@end
