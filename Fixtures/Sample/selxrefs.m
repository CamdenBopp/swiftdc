// Sprint 216 (X02): who sends a selector, and who only refers to it.
// Built with selector stubs (the default): viaStub's send is
// `bl _objc_msgSend$ping:`. selxrefsold.m, built with
// -fno-objc-msgsend-selector-stubs, sends the same selector by loading its
// selref into x1 and calling objc_msgSend. selxrefsraw.s adds the shapes
// that are not sends.
//
// True behaviour: `ping:` is sent at two sites (viaStub, viaSelref). It is
// loaded and not sent by reference (returns the SEL), by tailSelref's
// sibling unknownDispatcher (calls a function pointer, not the messenger),
// and by nothing else. `pong` is sent once (other). `unusedSel` has a
// selref nothing loads. `lonely` is a method nothing in the image sends:
// its method list entry names it through a selref, which no code loads. The C string "ping:" in __cstring is no selector.
#import <Foundation/Foundation.h>
@interface SX : NSObject
- (long)ping:(long)a;
- (long)pong;
- (long)lonely;
@end
@implementation SX
- (long)ping:(long)a { return a + 1; }
- (long)pong { return 7; }
- (long)lonely { return 3; }
@end
__attribute__((noinline)) long viaStub(SX *o) { return [o ping:1] + 2; }
__attribute__((noinline)) long other(SX *o) { return [o pong] + 2; }
__attribute__((noinline)) SEL reference(void) { return @selector(ping:); }
__attribute__((noinline)) const char *unrelatedString(void) { return "ping:"; }
