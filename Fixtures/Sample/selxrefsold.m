// See selxrefs.m. No selector stubs here: the send loads the selref.
#import <Foundation/Foundation.h>
@interface SX : NSObject
- (long)ping:(long)a;
@end
__attribute__((noinline)) long viaSelref(SX *o) { return [o ping:3] + 2; }
// A tail send: `b _objc_msgSend` with the selref in x1.
__attribute__((noinline)) long tailSelref(SX *o) { return [o ping:4]; }
// A super send: objc_msgSendSuper2 with the selref in x1.
@interface SY : SX
@end
@implementation SY
- (long)ping:(long)a { return [super ping:a] + 5; }
@end
