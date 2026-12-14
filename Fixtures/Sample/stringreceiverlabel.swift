// An imported method of a two-word value type takes its formals first and
// its by-value `self` in the registers after them (guaranteed, not x20):
//
//   s.hasPrefix(t)       : x0, x1 = t (argument), x2, x3 = s (self)
//   "lit".hasPrefix(s)   : x0, x1 = s, x2, x3 = "lit"
//   s.hasPrefix("lit")   : x0, x1 = "lit", x2, x3 = s
//
// TRUE behaviour of each function is its source line. Built at -Onone, -O
// and -Osize.

@inline(never) public func hpBoth(_ s: String, _ t: String) -> Bool { s.hasPrefix(t) }
@inline(never) public func hpLitSelf(_ s: String) -> Bool { "prefix-literal-long".hasPrefix(s) }
@inline(never) public func hpLitArg(_ s: String) -> Bool { s.hasPrefix("prefix-literal-long") }
@inline(never) public func hpSmallArg(_ s: String) -> Bool { s.hasPrefix("pre") }
@inline(never) public func makeText(_ n: Int) -> String { String(repeating: "x", count: n) }
// The receiver is a call's whole String result.
@inline(never) public func hpResultSelf(_ n: Int) -> Bool { makeText(n).hasPrefix("pre") }

// Controls. An in-image method of an in-image two-word struct already
// labels its receiver, and `lowercased()` takes only a receiver.
public struct Pair { public var a: Int; public var b: Int
    @inline(never) public func scaled(_ k: Int) -> Int { (a + b) * k } }
@inline(never) public func pairScaled(_ k: Int) -> Int { Pair(a: 3, b: 4).scaled(k) }
@inline(never) public func lower(_ s: String) -> String { s.lowercased() }

@inline(never) public func sink(_ n: Int) -> Int { n &* 3 }
// The call's result is tested and both arms call on: TRUE is
// sink("prefix-literal-long".hasPrefix(s) ? 10 : 20) + its Bool.
@inline(never) public func hpBoundLit(_ s: String) -> Int {
    let b = "prefix-literal-long".hasPrefix(s)
    return sink(b ? 10 : 20) + (b ? 1 : 0)
}

// The receiver is a stored String of self: TRUE is name.hasPrefix("pre").
public final class Holder {
    let name: String
    public init(name: String) { self.name = name }
    @inline(never) public func starts() -> Bool { name.hasPrefix("pre") }
}

// Control: a two-word struct that is no String, built from a String's two
// words. Its receiver is still a pair of words: TRUE is
// unsafeBitCast(makeText(n), to: Pair.self).scaled(2).
@inline(never) public func pairFromText(_ n: Int) -> Int { unsafeBitCast(makeText(n), to: Pair.self).scaled(2) }

// Control: a Pair whose two words are the small-string encoding of "pre"
// (0x657270, 0xE3 in the top byte). It is a Pair, never "pre".
@inline(never) public func pairLikeSmallString(_ k: Int) -> Int {
    Pair(a: 0x657270, b: Int(bitPattern: 0xE300_0000_0000_0000)).scaled(k)
}

// Other nonmutating String methods of libswiftCore: the receiver follows
// the formals (none for lowercased). TRUE: s.hasSuffix(t), s.uppercased()
@inline(never) public func hsBoth(_ s: String, _ t: String) -> Bool { s.hasSuffix(t) }
@inline(never) public func upper(_ s: String) -> String { s.uppercased() }
