// Sprint C03-c: closures the optimizer merged.
//
// LLVM's function merging keeps one body for functions that differ only in
// constants and appends one parameter per difference. Each original becomes
// a thunk that passes its own constant: `closure #1 in first` is
// `merged closure #1 (a, b, 1001)`, and the merged body reads that word in
// x2, after its two formals. At -Onone nothing is merged.

@inline(never) public func mix(_ a: Int, _ b: Int) -> Int { a ^ (b &* 31) }
@inline(never) public func blend(_ a: Double, _ b: Int) -> Int { Int(a) ^ (b &* 29) }
@inline(never) public func keep(_ f: @escaping (Int, Int) -> Int) -> (Int, Int) -> Int { f }
@inline(never) public func keepReal(_ f: @escaping (Double, Int) -> Int) -> (Double, Int) -> Int { f }
@inline(never) public func keepNone(_ f: @escaping () -> Int) -> () -> Int { f }

/// mix(mix(a, 1001), mix(b, a)) + mix(b, 7)
public func first() -> (Int, Int) -> Int { keep { a, b in mix(mix(a, 1001), mix(b, a)) &+ mix(b, 7) } }
/// The same with 2002.
public func second() -> (Int, Int) -> Int { keep { a, b in mix(mix(a, 2002), mix(b, a)) &+ mix(b, 7) } }
/// The same with 3003.
public func third() -> (Int, Int) -> Int { keep { a, b in mix(mix(a, 3003), mix(b, a)) &+ mix(b, 7) } }

/// A float formal beside the integer one: the appended constant is the
/// second general register, not the third. blend(a, 41) + blend(a, b)
public func realFirst() -> (Double, Int) -> Int { keepReal { a, b in blend(a, 41) &+ blend(a, b) &+ mix(b, 5) } }
/// The same with 43.
public func realSecond() -> (Double, Int) -> Int { keepReal { a, b in blend(a, 43) &+ blend(a, b) &+ mix(b, 5) } }

/// No formals: the constant is the body's only input. mix(mix(51, 3), 9) + mix(51, 4)
public func noneFirst() -> () -> Int { keepNone { mix(mix(51, 3), 9) &+ mix(51, 4) } }
/// The same with 53.
public func noneSecond() -> () -> Int { keepNone { mix(mix(53, 3), 9) &+ mix(53, 4) } }

/// A capture too: the forwarders are merged, with the context in x20.
/// mix(mix(a, 1001), mix(b, k)) + mix(b, 7)
public func capturingFirst(_ k: Int) -> (Int, Int) -> Int { keep { a, b in mix(mix(a, 1001), mix(b, k)) &+ mix(b, 7) } }
/// The same with 2002.
public func capturingSecond(_ k: Int) -> (Int, Int) -> Int { keep { a, b in mix(mix(a, 2002), mix(b, k)) &+ mix(b, 7) } }
