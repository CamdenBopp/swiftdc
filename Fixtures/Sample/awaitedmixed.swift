// Sprint A05-d. An awaited struct of one integer word and one Double
// resumes its caller with the integer in x0 and the Double in d0: the
// direct components are the continuation's parameters in field order
// (swift/lib/IRGen/GenCall.cpp), and the two register banks fill
// independently. Each function below returns straight from the resume.
// Built at -Onone and -O.

public struct Mixed { public var n: UInt64; public var d: Double }
/// The Double first: still d0 and x0.
public struct Flipped { public var d: Double; public var n: UInt64 }
/// Two Doubles: d0 and d1.
public struct Point { public var x: Double; public var y: Double }
/// A Float is four bytes of its register.
public struct Narrow { public var n: UInt64; public var f: Float }
/// Three registers.
public struct Three { public var a: UInt64; public var d: Double; public var b: UInt64 }
public enum Fault: Error { case low }

@inline(never) public func mixed(_ x: UInt64) async -> Mixed { Mixed(n: x &+ 71, d: 2.5) }
@inline(never) public func flipped(_ x: UInt64) async -> Flipped { Flipped(d: 4.5, n: x &+ 73) }
@inline(never) public func point(_ x: UInt64) async -> Point { Point(x: Double(x), y: 6.5) }
@inline(never) public func narrow(_ x: UInt64) async -> Narrow { Narrow(n: x, f: 1.5) }
@inline(never) public func three(_ x: UInt64) async -> Three { Three(a: x, d: 8.5, b: x &+ 1) }
@inline(never) public func typedMixed(_ x: UInt64) async throws(Fault) -> Mixed {
    if x == 0 { throw .low }
    return Mixed(n: x, d: 9.5)
}

// Returns mixed(x).n + 2.
@inline(never) public func countOf(_ x: UInt64) async -> UInt64 { await mixed(x).n &+ 2 }
// Returns mixed(x).d * 3.
@inline(never) public func realOf(_ x: UInt64) async -> Double { await mixed(x).d * 3 }
// Returns flipped(x).n ^ 5.
@inline(never) public func flippedCount(_ x: UInt64) async -> UInt64 { await flipped(x).n ^ 5 }
// Returns flipped(x).d - 7.
@inline(never) public func flippedReal(_ x: UInt64) async -> Double { await flipped(x).d - 7 }
// Returns p.y - p.x of one call.
@inline(never) public func spread(_ x: UInt64) async -> Double { let p = await point(x); return p.y - p.x }

// Controls: none of these results is named.
@inline(never) public func narrowCount(_ x: UInt64) async -> UInt64 { await narrow(x).n &+ 11 }
@inline(never) public func threeLast(_ x: UInt64) async -> UInt64 { await three(x).b &+ 13 }
@inline(never) public func typedCount(_ x: UInt64) async -> UInt64 { ((try? await typedMixed(x))?.n ?? 0) &+ 17 }
