#import <Foundation/Foundation.h>
#include <stdint.h>

typedef struct { long a, b, c, d, e; } FiveLongs;
typedef struct { uint32_t low, high; uint64_t b, c, d, e; } SplitWord;

@interface F08BufferBox : NSObject
- (FiveLongs)fiveLongs;
- (SplitWord)splitWord;
@end

@implementation F08BufferBox
// Returns five distinct longs. The caller provides the result address in x8.
- (FiveLongs)fiveLongs { return (FiveLongs){17, 29, 43, 61, 79}; }
// Returns the same number of bytes, with two fields in the first word.
- (SplitWord)splitWord { return (SplitWord){17, 29, 43, 61, 79, 97}; }
@end

// The regular arm64 messenger takes the indirect result address in x8.
// Clang can skip the send and initialize the result on the nil edge.
// For nil, all five returned longs are zero. Otherwise they come from the send.
__attribute__((noinline)) FiveLongs f08c_compiler_five(F08BufferBox *receiver) {
    return [receiver fiveLongs];
}

// For nil, high is zero. Otherwise it comes from the send.
__attribute__((noinline)) uint32_t f08c_compiler_high(F08BufferBox *receiver) {
    SplitWord result = [receiver splitWord];
    return result.high;
}

extern uint32_t f08c_exact(F08BufferBox *receiver, SEL selector, uint64_t seed);
extern uint32_t f08c_partial(F08BufferBox *receiver, SEL selector, uint64_t seed);
extern uint32_t f08c_other(F08BufferBox *receiver, SEL selector, uint64_t seed);
extern uint32_t f08c_overlap(F08BufferBox *receiver, SEL selector, uint64_t seed);
extern uint32_t f08c_no_zero(F08BufferBox *receiver, SEL selector, uint64_t seed);
extern uint32_t f08c_suffix(F08BufferBox *receiver, SEL selector, uint64_t seed);

// Takes an instance of F08BufferBox. Checks the five compiled result words
// and the authored controls with the appropriate selector.
BOOL f08c_check(F08BufferBox *receiver) {
    FiveLongs zero = f08c_compiler_five(nil);
    FiveLongs five = f08c_compiler_five(receiver);
    SEL sel = @selector(splitWord);
    const uint64_t seed = UINT64_C(0x1122334400000000);
    return zero.a == 0 && zero.b == 0 && zero.c == 0 && zero.d == 0 && zero.e == 0
        && five.a == 17 && five.b == 29 && five.c == 43 && five.d == 61 && five.e == 79
        && f08c_compiler_high(nil) == 0 && f08c_compiler_high(receiver) == 29
        && f08c_exact(nil, sel, seed) == 0 && f08c_exact(receiver, sel, seed) == 29
        && f08c_partial(nil, sel, seed) == 0x11223344 && f08c_other(nil, sel, seed) == 0x11223344
        && f08c_overlap(nil, sel, seed) == 0x00220000 && f08c_no_zero(nil, sel, seed) == 0x11223344
        && f08c_suffix(nil, sel, seed) == 0x11223344 && f08c_suffix(receiver, sel, seed) == 29;
}
