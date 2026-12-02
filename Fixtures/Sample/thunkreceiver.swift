// A dispatch thunk is entered with `self` in x20: a protocol
// requirement's value address or its Self metatype (the witness-method
// convention, swiftself). The implementation is another module's, so the
// caller always passes it. x20 is callee-saved, and a caller sets it
// once for several calls:
//
//     after:  mov x20, x0 ; bl sink ; ... ; bl dispatch thunk of hashValue.getter
//
// The standard library's protocols are resilient, so a generic function
// calls their requirements through thunks. Built at -Onone and -O.

@inline(never) public func sink(_ n: Int) -> Int { n &* 3 }

// The receiver is set, sink is called, then the getter: x's hash + sink(n).
@inline(never) public func after<T: Hashable>(_ x: T, _ n: Int) -> Int { let k = sink(n); return x.hashValue &+ k }
// One receiver for two calls: x's hash ^ x's hash.
@inline(never) public func twice<T: Hashable>(_ x: T) -> Int { x.hashValue ^ x.hashValue }
// Two receivers: a's hash - b's hash.
@inline(never) public func both<T: Hashable>(_ a: T, _ b: T) -> Int { a.hashValue &- b.hashValue }
// A static requirement, twice: x20 is T's metadata for both.
@inline(never) public func differ<T: Equatable>(_ a: T, _ b: T) -> Bool { (a == b) != (b == a) }
// The iterator lives in a buffer sized at run time: its address is in
// x20 for makeIterator and next, and is not a named value.
@inline(never) public func count<S: Sequence>(_ s: S) -> Int { var n = 0; for _ in s { n &+= 1 }; return n }
// An existential sequence. Unoptimized, the address in x20 at
// makeIterator is one this analysis does not follow: the receiver is
// there, and unknown.
@inline(never) public func sumAny(_ s: any Sequence<Int>) -> Int { var t = 0; for x in s { t &+= x }; return t }
