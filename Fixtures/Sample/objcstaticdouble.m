#import <Foundation/Foundation.h>

@interface DLReceiver : NSObject
- (void)take:(id)value;
@end
@implementation DLReceiver
- (void)take:(id)value { (void)value; }
@end

__attribute__((noinline)) void *dlReturnRawThreeHalf(void) { return (__bridge void *)@(3.5); }
__attribute__((noinline)) void dlTakeThreeHalf(DLReceiver *sink) { [sink take:@(3.5)]; }
__attribute__((noinline)) void dlTakeNegative(DLReceiver *sink) { [sink take:@(-2.25)]; }
__attribute__((noinline)) void dlTakeNegativeZero(DLReceiver *sink) { [sink take:@(-0.0)]; }
__attribute__((noinline)) void dlTakeFloat(DLReceiver *sink) { [sink take:@(1.5f)]; }
__attribute__((noinline)) void dlTakeInteger(DLReceiver *sink) { [sink take:@42]; }
__attribute__((noinline)) void dlTakeArgument(DLReceiver *sink, id value) { [sink take:value]; }

extern char dlDoubleClass __asm("_OBJC_CLASS_$_NSConstantDoubleNumber");
extern char dlStringClass __asm("_OBJC_CLASS_$_NSString");
struct DLRecord { void *isa; double value; };
struct DLPointerRecord { void *isa; void *value; };

__attribute__((section("__DATA_CONST,__objc_doubleobj"), used, aligned(8)))
static const struct DLRecord dlWrongClass = { &dlStringClass, 3.5 };
__attribute__((section("__DATA_CONST,__const"), used, aligned(8)))
static const struct DLRecord dlWrongSection = { &dlDoubleClass, 3.5 };
__attribute__((section("__DATA_CONST,__objc_doubleobj"), used, aligned(8)))
static const struct DLRecord dlInfinity = { &dlDoubleClass, __builtin_inf() };
__attribute__((section("__DATA_CONST,__objc_doubleobj"), used, aligned(8)))
static const struct DLPointerRecord dlFixedValue = { &dlDoubleClass, &dlStringClass };
static struct DLRecord dlWritable = { &dlDoubleClass, 3.5 };

__attribute__((noinline)) void dlTakeWrongClass(DLReceiver *sink) { [sink take:(__bridge id)&dlWrongClass]; }
__attribute__((noinline)) void dlTakeWrongSection(DLReceiver *sink) { [sink take:(__bridge id)&dlWrongSection]; }
__attribute__((noinline)) void dlTakeInfinity(DLReceiver *sink) { [sink take:(__bridge id)&dlInfinity]; }
__attribute__((noinline)) void dlTakeFixedValue(DLReceiver *sink) { [sink take:(__bridge id)&dlFixedValue]; }
__attribute__((noinline)) void dlTakeWritable(DLReceiver *sink) { [sink take:(__bridge id)&dlWritable]; }
__attribute__((noinline)) void dlTakeInterior(DLReceiver *sink) { [sink take:(__bridge id)(void *)((char *)&dlWrongClass + 8)]; }
