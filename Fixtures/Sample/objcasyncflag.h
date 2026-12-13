// Reduced fixture for sprint U02-c: completion-handler methods whose block
// carries a success flag, imported into Swift as throwing async. The flag,
// not the error's presence, decides the outcome, and the two declarations
// give it opposite senses.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CFLoader : NSObject
// Fails where ok is zero: `try await loader.checked()` -> Int.
- (void)checkedWithCompletionHandler:(void (^)(BOOL ok, long value, NSError *_Nullable error))handler
    __attribute__((swift_async_error(zero_argument, 1)));
// Fails where failed is nonzero: `try await loader.flagged()` -> Int.
- (void)flaggedWithCompletionHandler:(void (^)(BOOL failed, long value, NSError *_Nullable error))handler
    __attribute__((swift_async_error(nonzero_argument, 1)));
// A floating-point result travels in d0, so the error is in x1 although it
// is the block's second formal: `try await loader.ratio()` -> Double.
- (void)ratioWithCompletionHandler:(void (^)(double value, NSError *_Nullable error))handler;
// A struct result takes two registers: `try await loader.span()` -> NSRange.
- (void)spanWithCompletionHandler:(void (^)(NSRange value, NSError *_Nullable error))handler;
@end

NS_ASSUME_NONNULL_END
