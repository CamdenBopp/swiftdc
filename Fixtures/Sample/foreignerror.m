#import "foreignerror.h"

@implementation FEWorker
- (BOOL)perform:(BOOL)fail error:(NSError **)error {
    if (fail) {
        if (error) *error = [NSError errorWithDomain:@"FE" code:7 userInfo:nil];
        return NO;
    }
    return YES;
}
- (NSNumber *)produce:(BOOL)fail error:(NSError **)error {
    if (fail) {
        if (error) *error = [NSError errorWithDomain:@"FE" code:9 userInfo:nil];
        return nil;
    }
    return @41;
}
- (BOOL)inspect:(NSError **)slot { return slot != NULL; }
@end
