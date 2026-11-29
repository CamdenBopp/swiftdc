// One caller for each member receivernative.c runs. Each adds the member's
// result to `total` and 1 to `count`, so two `inout` addresses outlive the
// call in callee-saved registers, x20 often among them. Where `self` is the
// receiver's address it is in x20 at the call; where `self` travels by value
// or there is none, x20 is whatever this caller keeps there.
//
// Built against ReceiverKit, and with -D RESILIENT against
// ReceiverKitResilient. receivernative.c says which is which for each
// member, by running it.
#if RESILIENT
import ReceiverKitResilient
#else
import ReceiverKit
#endif

@inline(never) public func useOneSum(_ total: inout Int, _ count: inout Int, _ o: One) {
    total &+= o.sum(3); count &+= 1
}
@inline(never) public func useOneTwice(_ total: inout Int, _ count: inout Int, _ o: One) {
    total &+= o.twice; count &+= 1
}
@inline(never) public func useOneBump(_ total: inout Int, _ count: inout Int, _ o: inout One) {
    total &+= o.bump(3); count &+= 1
}
@inline(never) public func useOneFixed(_ total: inout Int, _ count: inout Int, _ o: One) {
    total &+= One.fixed(3); count &+= 1
}
@inline(never) public func useFrozenOneSum(_ total: inout Int, _ count: inout Int, _ o: FrozenOne) {
    total &+= o.sum(3); count &+= 1
}
@inline(never) public func useTwoSum(_ total: inout Int, _ count: inout Int, _ o: Two) {
    total &+= o.sum(3); count &+= 1
}
@inline(never) public func useFourSum(_ total: inout Int, _ count: inout Int, _ o: Four) {
    total &+= o.sum(3); count &+= 1
}
@inline(never) public func useFiveSum(_ total: inout Int, _ count: inout Int, _ o: Five) {
    total &+= o.sum(3); count &+= 1
}
// A static beside an instance member of the same by-address type: the
// first takes the receiver in x20, the second takes nothing.
@inline(never) public func useFiveFixed(_ total: inout Int, _ count: inout Int, _ o: Five) {
    total &+= o.sum(3) &+ Five.fixed(3); count &+= 1
}
@inline(never) public func useHolderSum(_ total: inout Int, _ count: inout Int, _ o: Holder) {
    total &+= o.sum(3); count &+= 1
}
@inline(never) public func useOpaqueSum(_ total: inout Int, _ count: inout Int, _ o: Opaque) {
    total &+= o.sum(3); count &+= 1
}
@inline(never) public func useEmptySum(_ total: inout Int, _ count: inout Int, _ o: Empty) {
    total &+= o.sum(3); count &+= 1
}
@inline(never) public func useFlagSum(_ total: inout Int, _ count: inout Int, _ o: Flag) {
    total &+= o.sum(3); count &+= 1
}
@inline(never) public func useCounterSum(_ total: inout Int, _ count: inout Int, _ o: Counter) {
    total &+= o.sum(3); count &+= 1
}
