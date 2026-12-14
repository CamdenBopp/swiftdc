#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@interface FEWorker : NSObject
// Imported as `func perform(_:) throws`: NO is failure, the error slot is
// the last parameter.
- (BOOL)perform:(BOOL)fail error:(NSError **)error;
// Imported as `func produce(_:) throws -> NSNumber`: nil is failure.
- (nullable NSNumber *)produce:(BOOL)fail error:(NSError **)error;
// Not an error convention: an ordinary NSError** data parameter.
- (BOOL)inspect:(NSError *_Nullable *_Nullable)slot NS_SWIFT_NOTHROW;
@end
NS_ASSUME_NONNULL_END
