// The runtime's property setter, reached by a tail call, is the ivar
// assignment it performs: on the object it is given.
//
// `objc_setProperty_atomic(object, _cmd, value, offset)` stores `value`
// in `object` at `offset`. At -O2 each method below is a few moves and
// `b objc_setProperty_atomic`.
//
//   setAname:       synthesized, on self: `self->_aname = arg0`.
//   setCname:       synthesized, copying: `self->_cname = [arg0 copy]`.
//   setMine:        hand-written, on self: `self->_aname = arg0`.
//   setOn:name:     on the OTHER object (`mov x0, x2`): the call itself,
//                   `objc_setProperty_atomic(arg0, ?, arg1, 8)`. It read
//                   `self->_aname = arg1`, a write self never gets.
#import <Foundation/Foundation.h>
#include <stddef.h>

extern void objc_setProperty_atomic(id object, SEL _cmd, id newValue, ptrdiff_t offset);

@interface SPKid : NSObject
@property (atomic, strong) NSString *aname;
@property (nonatomic, copy) NSString *cname;
- (void)setOn:(SPKid *)other name:(NSString *)name;
- (void)setMine:(NSString *)name;
@end

@implementation SPKid
- (void)setOn:(SPKid *)other name:(NSString *)name { objc_setProperty_atomic(other, _cmd, name, 8); }
- (void)setMine:(NSString *)name { objc_setProperty_atomic(self, _cmd, name, 8); }
@end
