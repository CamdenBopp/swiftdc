// `Unicode.Scalar` is one frozen UInt32 (`var _value: UInt32`), so as a
// formal it takes one general register and the formal after it the next.
// It was listed with String and Character as a value of two to four words,
// which placed nothing after it.

@inline(never) public func sink(_ x: UInt32) {}

/// s is w0 and k x1. True behaviour: Int(s.value) + k.
@inline(never) public func value(_ s: Unicode.Scalar, _ k: Int) -> Int { Int(s.value) &+ k }
/// k is x0, s w1 and j x2. True behaviour: k * 3 + Int(s.value) - j.
@inline(never) public func between(_ k: Int, _ s: Unicode.Scalar, _ j: Int) -> Int { k &* 3 &+ Int(s.value) &- j }
/// The result is one register too. True behaviour: the scalar k.
@inline(never) public func make(_ k: UInt8) -> Unicode.Scalar { Unicode.Scalar(k) }
/// A Character is a String's two words: k is x2, not x1.
/// True behaviour: k * 17.
@inline(never) public func afterCharacter(_ c: Character, _ k: Int) -> Int { k &* 17 }
/// A view of a scalar is another type, and so is a pair of scalars.
/// True behaviour of both: k * 19.
@inline(never) public func afterView(_ v: Unicode.Scalar.UTF8View, _ k: Int) -> Int { k &* 19 &+ v.count }
@inline(never) public func afterPair(_ p: (Unicode.Scalar, Unicode.Scalar), _ k: Int) -> Int { k &* 19 &+ Int(p.1.value) }

@inline(never) public func drive(_ k: Int) -> Int {
    sink(make(65).value)
    return value("a", k) &+ between(k, "b", 2) &+ afterCharacter("c", k)
        &+ afterView(Unicode.Scalar("d").utf8, k) &+ afterPair(("e", "f"), k)
}
