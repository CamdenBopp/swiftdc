// A weak reference loaded strongly and stored to a frame slot whose
// address objc_storeStrong is given, at -O0:
//
//   bl objc_loadWeakRetained; str x0, [sp, #0x18]; ldr x0, [sp, #0x18];
//   bl objc_msgSend$poke; add x0, sp, #0x18; mov x1, #0; bl objc_storeStrong
//
// The store is of the loadWeakRetained result. The send reloads it, so
// the call is spelled inside the send, below the store. Nothing above
// the store shows what x0 holds, and at entry x0 is the block: the
// stored value must not be printed as `x0`.
#import <Foundation/Foundation.h>

@interface WLSProbe : NSObject
- (void)poke;
- (void (^)(void))weakPoker;
@end

@implementation WLSProbe
- (void)poke {}
- (void (^)(void))weakPoker {
    __weak WLSProbe *weakSelf = self;
    return ^{ WLSProbe *strong = weakSelf; [strong poke]; };
}
@end
