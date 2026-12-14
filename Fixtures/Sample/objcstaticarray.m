#import <Foundation/Foundation.h>

@interface StaticArraySink : NSObject
- (void)take:(id)value;
@end
@implementation StaticArraySink
- (void)take:(id)value { (void)value; }
@end

__attribute__((noinline)) void saOne(StaticArraySink *sink) { [sink take:@[@"a"]]; }
__attribute__((noinline)) void saTwo(StaticArraySink *sink) { [sink take:@[@"a", @"b"]]; }
__attribute__((noinline)) void saEmpty(StaticArraySink *sink) { [sink take:@[]]; }
__attribute__((noinline)) void saDynamic(StaticArraySink *sink, id value) { [sink take:@[value]]; }
__attribute__((noinline)) void saMixed(StaticArraySink *sink) { [sink take:@[@"a", @42]]; }
__attribute__((noinline)) void saDictionary(StaticArraySink *sink) { [sink take:@{@"a": @"b"}]; }
__attribute__((noinline)) void *saReturn(void) { return (__bridge void *)@[@"a", @"b"]; }
