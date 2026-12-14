// Reduced fixture for sprints U02-a / U02-b: an Objective-C class whose
// completion-handler methods import into Swift as async.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CCLoader : NSObject
// Imported async, non-throwing: `await loader.name()` -> String.
- (void)nameWithCompletionHandler:(void (^)(NSString *))handler;
// Imported async, throwing: `try await loader.load()` -> String.
- (void)loadWithCompletionHandler:(void (^)(NSString *_Nullable, NSError *_Nullable))handler;
// Imported async, scalar result, with an ordinary formal before the block:
// `await loader.fetch(5)` -> Int. The block is argument 1, not 0.
- (void)fetch:(long)n completion:(void (^)(long))done;
// Completion block that is NOT last (declared with swift_async, index 1):
// `await loader.early(timeout: 3)` -> Int.
- (void)earlyWithCompletionHandler:(void (^)(long))handler timeout:(long)t NS_SWIFT_ASYNC(1);

// Two blocks: `progress` stays an ordinary closure parameter and `done` is the
// completion: `await loader.run({ ... })` -> Int. Slot 0 is NOT the completion.
- (void)run:(void (^)(long))progress completionHandler:(void (^)(long))done;
// A floating-point formal before the block: the block travels in x2 although
// it is the selector's second argument. `await loader.scale(1.5)` -> Int.
- (void)scale:(double)f completion:(void (^)(long))done;

// Negative controls.
// An ordinary callback, called zero or many times. Not imported async.
- (void)each:(long)n callback:(void (^)(long))cb NS_SWIFT_DISABLE_ASYNC;
// A handler that is stored and never called.
- (void)keepWithCompletionHandler:(void (^)(long))handler NS_SWIFT_DISABLE_ASYNC;
// Selector ends in completionHandler: but the argument is an object.
- (void)registerCompletionHandler:(NSObject *)completionHandler;
- (void)noteWithCompletionHandler:(long)token;
@end

NS_ASSUME_NONNULL_END
