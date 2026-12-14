#import "objcasynccompletion.h"

@implementation CCLoader {
    void (^_kept)(long);
    NSObject *_registered;
    long _token;
}
- (void)nameWithCompletionHandler:(void (^)(NSString *))handler { handler(@"name"); }
- (void)loadWithCompletionHandler:(void (^)(NSString *, NSError *))handler {
    dispatch_async(dispatch_get_global_queue(0, 0), ^{ handler(@"loaded", nil); });
}
- (void)fetch:(long)n completion:(void (^)(long))done { done(n + 32); }
- (void)earlyWithCompletionHandler:(void (^)(long))handler timeout:(long)t { handler(t * 2); }
- (void)run:(void (^)(long))progress completionHandler:(void (^)(long))done { progress(1); progress(2); done(3); }
- (void)scale:(double)f completion:(void (^)(long))done { done((long)(f * 2)); }
- (void)each:(long)n callback:(void (^)(long))cb { for (long i = 0; i < n; i++) cb(i); }
- (void)keepWithCompletionHandler:(void (^)(long))handler { _kept = [handler copy]; }
- (void)registerCompletionHandler:(NSObject *)completionHandler { _registered = completionHandler; }
- (void)noteWithCompletionHandler:(long)token { _token = token; }
@end
