#import "objcasyncflag.h"

@implementation CFLoader
- (void)checkedWithCompletionHandler:(void (^)(BOOL, long, NSError *))handler { handler(YES, 37, nil); }
- (void)flaggedWithCompletionHandler:(void (^)(BOOL, long, NSError *))handler { handler(NO, 41, nil); }
- (void)ratioWithCompletionHandler:(void (^)(double, NSError *))handler { handler(1.5, nil); }
- (void)spanWithCompletionHandler:(void (^)(NSRange, NSError *))handler { handler(NSMakeRange(3, 4), nil); }
@end
