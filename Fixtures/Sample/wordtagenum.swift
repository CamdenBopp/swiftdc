// A single-payload enum whose payload is one word-sized scalar with no
// spare bits: the empty cases take a ninth tag byte, and the enum lowers
// like `UInt64?`, `{ i64, i8 }`: the payload in one integer register, the
// tag in the next, the formal after it in the third.
//
// TRUE:
//   pick(.count(n), k) = n,  pick(.missing, k) = k
//   pickRoute(e, k)    = mix(k, 100)              k is in x2
//   passOn(e, k)       = pick(e, k &+ 100)        e stays two registers
//   wide(.big(d), k)   = mix(k, 7)                a Double payload: also two registers
//   notWord(.p(r), k)  = mix(k, 9)                a class payload has spare bits:
//                                                 eight bytes, one register
//   twoPayloads(e, k)  = mix(k, 11)               two payload cases: another
//                                                 strategy, not claimed
//   pairRoute(e, k)    = mix(k, 13) iff e is .b   two word payloads: tags
//                                                 a=0, b=1, empty=2 in x1

public enum Tally { case count(UInt64); case missing }
public enum Wide { case big(Double); case none; case other }
public final class Ref { public var n = 1; public init() {} }
public enum Pointer { case p(Ref); case empty }
public enum TwoPayloads { case word(UInt64); case byte(UInt8); case none }

@inline(never) public func mix(_ a: Int, _ b: Int) -> Int { a &* 31 &+ b }
@inline(never) public func pick(_ e: Tally, _ k: Int) -> Int {
    switch e { case .count(let n): return Int(truncatingIfNeeded: n); case .missing: return k }
}
@inline(never) public func pickRoute(_ e: Tally, _ k: Int) -> Int {
    if case .missing = e { return mix(k, 100) }
    return mix(k, 101)
}
@inline(never) public func passOn(_ e: Tally, _ k: Int) -> Int { pick(e, k &+ 100) }
@inline(never) public func wide(_ e: Wide, _ k: Int) -> Int {
    if case .big = e { return mix(k, 7) }
    return mix(k, 8)
}
@inline(never) public func notWord(_ e: Pointer, _ k: Int) -> Int {
    if case .p = e { return mix(k, 9) }
    return mix(k, 10)
}
@inline(never) public func twoPayloads(_ e: TwoPayloads, _ k: Int) -> Int {
    if case .word = e { return mix(k, 11) }
    return mix(k, 12)
}
public enum Pair { case a(UInt64); case b(UInt64); case empty }
@inline(never) public func pairRoute(_ e: Pair, _ k: Int) -> Int {
    if case .b = e { return mix(k, 13) }
    return mix(k, 14)
}
