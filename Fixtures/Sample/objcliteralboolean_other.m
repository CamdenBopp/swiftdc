// `___kCFBooleanTrue` bound to a library that is not CoreFoundation is an
// ordinary address, not `@YES`: the name alone proves nothing.
#import <objc/NSObject.h>

@interface FLOtherSink : NSObject
- (void)take:(id)value;
@end

extern int __kCFBooleanTrue;

__attribute__((noinline)) void flPassImpostor(FLOtherSink *sink) {
    [sink take:(__bridge id)(void *)&__kCFBooleanTrue];
}

__attribute__((noinline)) id flReturnImpostor(void) {
    return (__bridge id)(void *)&__kCFBooleanTrue;
}

__attribute__((noinline)) void *flReturnImpostorRaw(void) {
    return (void *)&__kCFBooleanTrue;
}
