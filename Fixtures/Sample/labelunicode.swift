// Initializers that differ only in an argument label, where the label is
// not an ASCII identifier. The demangler prints a label as its bytes and
// a colon (`init(größe: Swift.Int)`), a raw one with its backticks and
// U+00A0 for each space, and `_` only where the parameter has no label.
//     bl init(größe:)   ; adds x0, x0, #1
//     bl init(_:)       ; subs x0, x0, #1
//     bl init(`a b`:)   ; adds x0, x0, #3
public struct U {
    var s: Int
    // True behaviour: s = x + 1.
    @inline(never) public init(größe x: Int) { s = x &+ 1 }
    // True behaviour: s = x - 1.
    @inline(never) public init(_ x: Int) { s = x &- 1 }
    // True behaviour: s = x + 3.
    @inline(never) public init(`a b` x: Int) { s = x &+ 3 }
    // True behaviour: s = x + k*7.
    @inline(never) public init(größe x: Int, k: Int) { s = x &+ k &* 7 }
}
// True behaviour: U(größe: a).s + U(b).s, two different initializers.
@inline(never) public func mk(_ a: Int, _ b: Int) -> Int { U(größe: a).s &+ U(b).s }
// True behaviour: U(`a b`: a).s ^ U(größe: b, k: a).s.
@inline(never) public func mkRaw(_ a: Int, _ b: Int) -> Int { U(`a b`: a).s ^ U(größe: b, k: a).s }
