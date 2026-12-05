// Objective-C sends that pass a two-long struct by value.
//
// Lowering (Apple arm64, AAPCS64): a non-HFA struct of 16 bytes or less
// takes two consecutive x registers. `take:tail:` with self in x0 and _cmd
// in x1 passes Pair.a in x2, Pair.b in x3 and tail in x4. An HFA of two
// doubles takes d0 and d1 and leaves the tail in x2.
//
// TRUE behaviour of each sender:
//   -[F5Typed sendSelf]          [self take:(Pair){3,4} tail:9]    x2=3 x3=4 x4=9
//   -[F5Typed sendSelfRuntime:]  [self take:(Pair){a,a+1} tail:9]  x2=a x3=a+1 x4=9
//   -[F5Sub sendInherited]       [self take:(Pair){5,6} tail:11]   inherited declaration
//   -[F5Holder sendIvar]         [_typed take:(Pair){7,8} tail:13] typed ivar receiver
//   -[F5Holder sendId:]          [(id)x take:(Pair){3,4} tail:9]   receiver class unknown
//   -[F5Holder sendLocal:]       [(F5Typed *)x take:(Pair){3,4} tail:9] typed in source only
//   -[F5Typed sendHFA]           [self pt:(H){2.5,8.0} tail:15]    d0=2.5 d1=8.0 x2=15
//   -[F5Clash sendClash]         [self take:(Pair){3,4} tail:9] on a class whose category
//                                redeclares take:tail: as (double, long): two encodings
//   -[F5Typed sendPartial:]      Pair.a constant, Pair.b loaded from memory
//   -[F5Typed sendFromArgs:b:]   [self take:(Pair){a,b} tail:9]     x2, x3 pass through
//   -[F5Typed forward:]          [self take:p tail:9] with p this method's own Pair
//   -[F5Typed sendResult]        [self take:[self pair] tail:9]     one send's x0,x1 handed on
//   -[F5Typed sendSpilled]       [self a:1 b:2 c:3 d:4 e:5 take:(Pair){6,7} tail:8]
//                                x2-x6 full, Pair at sp+0..16, x7 unused, tail at sp+16
//   -[F5Typed sendSmall]         [self small:(Small){3,4} tail:9]   both ints in x2 (0x400000003)
//   -[F5Typed sendMixed:]        [self mixed:(Mixed){p,4} tail:9]   pointer and long, x2 x3
//   +[F5Typed classSend]         [self ctake:(Pair){3,4} tail:9]    class-side declaration
//
// Built at -O0, -O1 and -Os, and again with -DF05C_CLASH, which adds F5Clash.
#import <Foundation/Foundation.h>

typedef struct { long a, b; } Pair;
typedef struct { double x, y; } H;
typedef struct { int a, b; } Small;
typedef struct { void *p; long n; } Mixed;

@interface F5Typed : NSObject { @public long _sum; double _fsum; }
- (void)take:(Pair)p tail:(long)n;
- (void)pt:(H)h tail:(long)n;
- (void)sendSelf;
- (void)sendSelfRuntime:(long)a;
- (void)sendHFA;
- (void)sendPartial:(long *)p;
- (Pair)pair;
- (void)a:(long)a b:(long)b c:(long)c d:(long)d e:(long)e take:(Pair)p tail:(long)n;
- (void)small:(Small)s tail:(long)n;
- (void)mixed:(Mixed)m tail:(long)n;
+ (void)ctake:(Pair)p tail:(long)n;
@end

static long gSink;

@implementation F5Typed
- (void)take:(Pair)p tail:(long)n { _sum = p.a * 100 + p.b * 10 + n; }
- (void)pt:(H)h tail:(long)n { _fsum = h.x + h.y + (double)n; }
- (void)sendSelf { [self take:(Pair){3, 4} tail:9]; }
- (void)sendSelfRuntime:(long)a { [self take:(Pair){a, a + 1} tail:9]; }
- (void)sendHFA { [self pt:(H){2.5, 8.0} tail:15]; }
- (void)sendPartial:(long *)p { [self take:(Pair){3, *p} tail:9]; }
- (Pair)pair { return (Pair){_sum, _sum + 1}; }
- (void)a:(long)a b:(long)b c:(long)c d:(long)d e:(long)e take:(Pair)p tail:(long)n { _sum = p.a + n; }
- (void)small:(Small)s tail:(long)n { _sum = s.a + s.b + n; }
- (void)mixed:(Mixed)m tail:(long)n { _sum = m.n + n; }
+ (void)ctake:(Pair)p tail:(long)n { gSink = p.a + p.b + n; }
- (void)sendFromArgs:(long)a b:(long)b { [self take:(Pair){a, b} tail:9]; }
- (void)forward:(Pair)p { [self take:p tail:9]; }
- (void)sendResult { [self take:[self pair] tail:9]; }
- (void)sendSpilled { [self a:1 b:2 c:3 d:4 e:5 take:(Pair){6, 7} tail:8]; }
- (void)sendSmall { [self small:(Small){3, 4} tail:9]; }
- (void)sendMixed:(void *)p { [self mixed:(Mixed){p, 4} tail:9]; }
+ (void)classSend { [self ctake:(Pair){3, 4} tail:9]; }
@end

@interface F5Sub : F5Typed
- (void)sendInherited;
@end
@implementation F5Sub
- (void)sendInherited { [self take:(Pair){5, 6} tail:11]; }
@end

@interface F5Holder : NSObject { F5Typed *_typed; }
- (void)sendIvar;
- (void)sendId:(id)x;
- (void)sendLocal:(id)x;
@end
@implementation F5Holder
- (void)sendIvar { [_typed take:(Pair){7, 8} tail:13]; }
- (void)sendId:(id)x { [x take:(Pair){3, 4} tail:9]; }
- (void)sendLocal:(id)x { F5Typed *t = x; [t take:(Pair){3, 4} tail:9]; }
@end

#ifdef F05C_CLASH
// Negative: the class and a category of it declare the selector with
// different encodings, so no one declaration applies.
@interface F5Clash : NSObject { @public long _sum; }
- (void)take:(Pair)p tail:(long)n;
- (void)sendClash;
@end
@implementation F5Clash
- (void)take:(Pair)p tail:(long)n { _sum = p.a + p.b + n; }
- (void)sendClash { [self take:(Pair){3, 4} tail:9]; }
@end
@interface F5Clash (Other)
@end
@implementation F5Clash (Other)
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"
- (void)take:(double)p tail:(long)n { _sum = (long)p + n; }
#pragma clang diagnostic pop
@end
#endif
