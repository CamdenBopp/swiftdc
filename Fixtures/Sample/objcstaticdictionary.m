#import <Foundation/Foundation.h>
@interface DictSink : NSObject
- (void)take:(id)value;
@end
@implementation DictSink
- (void)take:(id)value { (void)value; }
@end
__attribute__((noinline)) void diOne(DictSink *sink) { [sink take:@{@"k": @"v"}]; }
__attribute__((noinline)) void diTwo(DictSink *sink) { [sink take:@{@"a": @"x", @"b": @"y"}]; }
__attribute__((noinline)) void diThree(DictSink *sink) { [sink take:@{@"one": @"red", @"two": @"green", @"three": @"blue"}]; }
__attribute__((noinline)) void diMixed(DictSink *sink) { [sink take:@{@"n": @42}]; }
__attribute__((noinline)) void diEmpty(DictSink *sink) { [sink take:@{}]; }
__attribute__((noinline)) void diDynamic(DictSink *sink, id value) { [sink take:@{@"k": value}]; }
__attribute__((noinline)) void *diReturn(void) { return (__bridge void *)@{@"k": @"v"}; }
__attribute__((noinline)) void diMixedKey(DictSink *sink) { [sink take:@{@42: @"v"}]; }
