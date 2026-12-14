// Sprint E05-b. A function that hands a typed-throwing call's outcome on
// keeps one `ret` when optimized. x21 is only a flag under typed throws
// and the error travels in x0, so both outcomes leave through two selects
// on the flag:
//
//     bl pick; mov w8, #1; and x9, x0, #0xff; cmp x21, #0
//     csel x21, x21, x8, eq      // the flag, kept or set
//     csinc x0, x9, x0, ne       // threw: the error; returned: result + 1
//     ret
//
// That exit throws exactly when `pick` threw, with pick's own error, and
// otherwise returns the value built from its result. -Onone keeps a
// branch on x21 and two exits.
//
// typedselectforward.s holds the authored bodies: the shapes that must
// keep declining, and two the compiler could emit but does not here.

public enum Fault: Error { case low, mid, high }
/// Two cases: the tag is one bit.
public enum Side: Error { case left, right }
public enum Other: Error { case a, b, c }
/// Five words: returned through x8, which moves a typed error to a buffer.
public struct Big { public var a, b, c, d, e: Int }

@inline(never) public func note(_ n: Int) { print(n) }
@inline(never) public func count(_ x: Int) -> Int { note(x); return x &+ 2 }

/// Throws .high for a negative x, otherwise returns x * 3.
@inline(never) public func pick(_ x: Int) throws(Fault) -> Int {
    if x < 0 { throw .high }
    note(x)
    return x &* 3
}
/// Throws .right for a negative x, otherwise returns x * 5.
@inline(never) public func pickSide(_ x: Int) throws(Side) -> Int {
    if x < 0 { throw .right }
    note(x)
    return x &* 5
}
/// Throws .c for a negative x, otherwise returns x * 7.
@inline(never) public func pickOther(_ x: Int) throws(Other) -> Int {
    if x < 0 { throw .c }
    note(x)
    return x &* 7
}
/// Throws .mid for a negative x: the error goes through the buffer in x1.
@inline(never) public func pickBig(_ x: Int) throws(Fault) -> Big {
    if x < 0 { throw .mid }
    note(x)
    return Big(a: x, b: x, c: x, d: x, e: x)
}

/// Throws what pick throws, otherwise returns pick(x) + 1.
@inline(never) public func forward(_ x: Int) throws(Fault) -> Int { try pick(x) &+ 1 }
/// Throws what pick throws, otherwise returns pick(x).
@inline(never) public func forwardPlain(_ x: Int) throws(Fault) -> Int { try pick(x) }
/// Throws what pickSide throws, otherwise returns pickSide(x) ^ 5. Not
/// `+ 1`: the function merger would fold it into `forward`.
@inline(never) public func forwardSide(_ x: Int) throws(Side) -> Int { try pickSide(x) ^ 5 }
/// Throws what pick throws, otherwise returns pick(x) as a Double, in d0:
/// the result is not in the register the error shares.
@inline(never) public func forwardDouble(_ x: Int) throws(Fault) -> Double { Double(try pick(x)) }
/// Throws what pick throws, otherwise returns 7: no value of pick's.
@inline(never) public func constant(_ x: Int) throws(Fault) -> Int { _ = try pick(x); return 7 }
/// Returns pick(x) + 1, or -1 where pick threw: the flag picks between
/// two values and the function throws nothing.
@inline(never) public func caught(_ x: Int) -> Int {
    do { return try pick(x) &+ 1 } catch { return -1 }
}
/// Throws .low for a negative x. An authored body calls it as if it
/// were synchronous.
@inline(never) public func pickAsync(_ x: Int) async throws(Fault) -> Int {
    if x < 0 { throw .low }
    return x
}
