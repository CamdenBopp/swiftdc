// Enums with several payload cases, each one word-sized scalar with no
// spare bits. The multi-payload strategy lays the payload area out as one
// integer chunk and adds an extra tag byte, so the enum lowers to
// `{ i64, i8 }` like a single-payload one: payload in x0, tag in w1, the
// next formal in x2. Payload case i is tag i; the empty cases share the
// next tag and are told apart by the payload word.
//
// TRUE:
//   route(.first(n), k) = mix(n, 1), .second(n): mix(n, 2), .neither: mix(k, 3)
//   carry(e, k)          = route(e, k &+ 100)     e stays two registers
//   triple(e, k)         = mix(k, 4) for .x, mix(k, 5) otherwise
//   mixed(.obj(r), k)    = mix(k, 6) else mix(k, 7)   a class payload beside
//                                                      a word: not claimed
//   narrow(.b(v), k)     = mix(k, 8) else mix(k, 9)   a three-byte enum in
//                                                      one register: not claimed

public final class Node { public var n = 1; public init() {} }
public enum Either { case first(UInt64); case second(Int); case neither }
public enum Trio { case x(Double); case y(Int); case z(UInt); case off; case on }
public enum Mixed { case obj(Node); case word(UInt64); case none }
public enum Narrow { case b(UInt8); case h(UInt16); case none }

@inline(never) public func mix(_ a: Int, _ b: Int) -> Int { a &* 31 &+ b }
@inline(never) public func route(_ e: Either, _ k: Int) -> Int {
    switch e {
    case .first(let n): return mix(Int(truncatingIfNeeded: n), 1)
    case .second(let n): return mix(n, 2)
    case .neither: return mix(k, 3)
    }
}
@inline(never) public func carry(_ e: Either, _ k: Int) -> Int { route(e, k &+ 100) }
@inline(never) public func triple(_ e: Trio, _ k: Int) -> Int {
    if case .x = e { return mix(k, 4) }
    return mix(k, 5)
}
@inline(never) public func mixed(_ e: Mixed, _ k: Int) -> Int {
    if case .obj = e { return mix(k, 6) }
    return mix(k, 7)
}
@inline(never) public func narrow(_ e: Narrow, _ k: Int) -> Int {
    if case .b = e { return mix(k, 8) }
    return mix(k, 9)
}
