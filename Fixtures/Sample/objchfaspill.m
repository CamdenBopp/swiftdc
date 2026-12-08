// An HFA that does not fit the FP registers left (sprint #133, L10-b).
// AAPCS64: with v0-v6 taken, `struct H { double a, b; }` needs two v
// registers, so it goes whole to the stack (never split at v7), the
// NSRN becomes 8, and the double after it is stack-placed too; the long
// stays in the GP bank. clang -O1/-O2 for selfH7: d0-d6 = 1.5…7.5, H at
// [sp] and [sp, #8], d at [sp, #16], n in x2, d7 never written.
// TRUE: selfH7 sends `n:10 d:11.5`; selfM7's `{double; long}` is no HFA
// and goes in x2/x3, n in x4, d in d7; selfF6's H fits in d6/d7 and d
// goes to [sp].
#import <Foundation/Foundation.h>

struct H { double a, b; };
struct M { double a; long b; };

extern void hfa_sinkd(double);
extern void hfa_sinkl(long);

@interface HFASpill : NSObject
- (void)selfH7;
- (void)selfM7;
- (void)selfF6;
@end

@implementation HFASpill
- (double)a0:(double)a0 a1:(double)a1 a2:(double)a2 a3:(double)a3 a4:(double)a4 a5:(double)a5 a6:(double)a6
           h:(struct H)h n:(long)n d:(double)d {
    hfa_sinkd(a6); hfa_sinkd(h.b); hfa_sinkl(n); hfa_sinkd(d); return 0;
}
- (double)a0:(double)a0 a1:(double)a1 a2:(double)a2 a3:(double)a3 a4:(double)a4 a5:(double)a5 a6:(double)a6
           m:(struct M)m n:(long)n d:(double)d {
    hfa_sinkd(a6); hfa_sinkl(m.b); hfa_sinkl(n); hfa_sinkd(d); return 0;
}
- (double)a0:(double)a0 a1:(double)a1 a2:(double)a2 a3:(double)a3 a4:(double)a4 a5:(double)a5
           h:(struct H)h n:(long)n d:(double)d {
    hfa_sinkd(a5); hfa_sinkd(h.b); hfa_sinkl(n); hfa_sinkd(d); return 0;
}
- (void)selfH7 {
    struct H h = { 8.5, 9.5 };
    [self a0:1.5 a1:2.5 a2:3.5 a3:4.5 a4:5.5 a5:6.5 a6:7.5 h:h n:10 d:11.5];
}
- (void)selfM7 {
    struct M m = { 8.5, 9 };
    [self a0:1.5 a1:2.5 a2:3.5 a3:4.5 a4:5.5 a5:6.5 a6:7.5 m:m n:10 d:11.5];
}
- (void)selfF6 {
    struct H h = { 7.5, 8.5 };
    [self a0:1.5 a1:2.5 a2:3.5 a3:4.5 a4:5.5 a5:6.5 h:h n:10 d:11.5];
}
@end

void hfa_sinkd(double value) { __asm__ volatile("" :: "w"(value)); }
void hfa_sinkl(long value) { __asm__ volatile("" :: "r"(value)); }
