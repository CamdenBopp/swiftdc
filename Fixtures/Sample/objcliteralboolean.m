// A boxed BOOL is the CoreFoundation boolean object. The call loads its
// pointer once from a GOT bind to ___kCFBooleanTrue or False. A similarly
// named pointer variable must remain a distinct value.
#import <Foundation/Foundation.h>

@interface FLBoolSink : NSObject
- (void)take:(id)value;
@end
@implementation FLBoolSink
- (void)take:(id)value { (void)value; }
@end

__attribute__((noinline)) void flPassYes(FLBoolSink *sink) { [sink take:@YES]; }
__attribute__((noinline)) void flPassNo(FLBoolSink *sink) { [sink take:@NO]; }
__attribute__((noinline)) void flPassPointerVariable(FLBoolSink *sink) {
    [sink take:(__bridge id)kCFBooleanTrue];
}
__attribute__((noinline)) void flPassOther(FLBoolSink *sink) {
    [sink take:(__bridge id)&kCFTypeArrayCallBacks];
}
__attribute__((noinline)) id flReturnYes(void) { return @YES; }
__attribute__((noinline)) id flReturnNo(void) { return @NO; }
// These returns load a pointer variable or another object, not the boxed BOOL.
__attribute__((noinline)) id flReturnPointerVariable(void) { return (__bridge id)kCFBooleanTrue; }
__attribute__((noinline)) id flReturnOther(void) { return (__bridge id)&kCFTypeArrayCallBacks; }
__attribute__((noinline)) void *flReturnPointerRaw(void) { return (void *)kCFBooleanTrue; }
__attribute__((noinline)) void *flReturnOtherRaw(void) { return (void *)&kCFTypeArrayCallBacks; }

// A writable global that starts as the same object. The program can store
// anything in it (flSetSlot), so a load of it is the variable, not `@YES`.
extern const struct __CFBoolean __kCFBooleanTrue;
void *flSlot = (void *)&__kCFBooleanTrue;
__attribute__((noinline)) void flSetSlot(void *value) { flSlot = value; }
__attribute__((noinline)) id flReturnWritableSlot(void) { return (__bridge id)flSlot; }
__attribute__((noinline)) void *flReturnWritableRaw(void) { return flSlot; }
__attribute__((noinline)) void flPassWritableSlot(FLBoolSink *sink) { [sink take:(__bridge id)flSlot]; }
