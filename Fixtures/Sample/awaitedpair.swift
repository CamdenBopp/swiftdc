// An awaited call that returns a two-word struct resumes its caller with
// one field in x0 and the other in x1: the direct components of an async
// result are the continuation's parameters (swift/lib/IRGen/GenCall.cpp).
// Neither register alone is the struct. Each function below returns
// straight from the resume, with no executor hop between.
// Built at -Onone and -O.

public struct Pair { public var a: UInt64; public var b: UInt64 }
public struct Triple { public var a: UInt64; public var b: UInt64; public var c: UInt64 }
/// A general and a floating-point register.
public struct Mixed { public var n: UInt64; public var d: Double }
/// Two fields in one word.
public struct Halves { public var lo: UInt32; public var hi: UInt32 }
/// Sixteen bytes by alignment, twelve of them fields.
public struct Uneven { public var a: UInt64; public var b: UInt32 }
public enum Fault: Error { case low, high }

@inline(never) public func pair(_ x: UInt64) async -> Pair { Pair(a: x &+ 19, b: x &+ 71) }
@inline(never) public func triple(_ x: UInt64) async -> Triple { Triple(a: x, b: x &+ 1, c: x &+ 2) }
@inline(never) public func mixed(_ x: UInt64) async -> Mixed { Mixed(n: x, d: 2.5) }
@inline(never) public func halves(_ x: UInt64) async -> Halves { Halves(lo: UInt32(truncatingIfNeeded: x), hi: 7) }
@inline(never) public func uneven(_ x: UInt64) async -> Uneven { Uneven(a: x, b: 9) }
@inline(never) public func maybe(_ x: UInt64) async -> UInt64? { x == 0 ? nil : x }
@inline(never) public func throwingPair(_ x: UInt64) async throws -> Pair {
    if x == 0 { throw Fault.low }
    return Pair(a: x, b: x &+ 3)
}
@inline(never) public func typedPair(_ x: UInt64) async throws(Fault) -> Pair {
    if x == 0 { throw .high }
    return Pair(a: x, b: x &+ 5)
}

// Returns pair(x).b.
@inline(never) public func second(_ x: UInt64) async -> UInt64 { await pair(x).b }
// Returns pair(x).a + 1. (Each body differs a little, or the function
// merger folds them into one.)
@inline(never) public func first(_ x: UInt64) async -> UInt64 { await pair(x).a &+ 1 }
// Returns pair(x).b - pair(x).a of one call.
@inline(never) public func spread(_ x: UInt64) async -> UInt64 { let p = await pair(x); return p.b &- p.a }
// An untyped error travels in x20, beside both fields. Returns b ^ 1.
@inline(never) public func secondOrThrow(_ x: UInt64) async throws -> UInt64 { try await throwingPair(x).b ^ 1 }

// Three registers: returns triple(x).c + 4.
@inline(never) public func third(_ x: UInt64) async -> UInt64 { await triple(x).c &+ 4 }
// One of each bank: returns mixed(x).n + 2.
@inline(never) public func mixedCount(_ x: UInt64) async -> UInt64 { await mixed(x).n &+ 2 }
// One register holds both fields: returns halves(x).hi.
@inline(never) public func upperHalf(_ x: UInt64) async -> UInt32 { await halves(x).hi }
// The second register is a 32-bit field: returns uneven(x).a + 3.
@inline(never) public func unevenFirst(_ x: UInt64) async -> UInt64 { await uneven(x).a &+ 3 }
// A payload and a tag, which is no field: returns the payload or 0.
@inline(never) public func maybeValue(_ x: UInt64) async -> UInt64 { await maybe(x) ?? 0 }
// A typed error shares x0 with the result. Returns b, or 2 on a throw.
@inline(never) public func typedSecond(_ x: UInt64) async -> UInt64 {
    do { return try await typedPair(x).b } catch { return 2 }
}
