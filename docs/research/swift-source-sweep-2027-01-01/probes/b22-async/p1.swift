// Probe 1: how arguments and results travel for async functions.
public struct Big { public var a: Int, b: Int, c: Int, d: Int, e: Int }
public enum E: Error { case x, y }
public protocol P { func work(_ n: Int) async throws -> Int }
open class C { public init() {}
  @inline(never) open func meth(_ n: Int) async -> Int { n &+ 1 } }

// indirect result: pointer travels as the first ordinary argument (x0), not x8
@inline(never) public func makeBig(_ n: Int) async -> Big { Big(a: n, b: n &+ 1, c: n &+ 2, d: n &+ 3, e: n &+ 4) }
@inline(never) public func useBig(_ n: Int) async -> Int { let b = await makeBig(n &+ 7); return b.c &+ b.e }

// generic: indirect result x0, value x1, metadata x2
@inline(never) public func ident<T>(_ v: T) async -> T { v }
@inline(never) public func useIdent(_ n: Int) async -> Int { await ident(n &* 3) }

// more than eight integer arguments: the rest go on the stack under swifttailcc
@inline(never) public func many(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int, _ i: Int, _ j: Int) async -> Int { a &+ b &+ c &+ d &+ e &+ f &+ g &+ h &+ i &* j }
@inline(never) public func useMany(_ n: Int) async -> Int { await many(n, 2, 3, 4, 5, 6, 7, 8, 9, 10) }

// untyped throws: error arrives in the resume funclet's x20
@inline(never) public func risky(_ n: Int) async throws -> Int { if n == 3 { throw E.x }; return n &+ 5 }
@inline(never) public func useRisky(_ n: Int) async -> Int { do { return try await risky(n) } catch { return -1 } }

// typed throws with a direct error
@inline(never) public func typed(_ n: Int) async throws(E) -> Int { if n == 3 { throw .y }; return n &+ 9 }
@inline(never) public func useTyped(_ n: Int) async -> Int { do { return try await typed(n) } catch { return error == .x ? -1 : -2 } }

// closure: await through a thick async function value
@inline(never) public func callClosure(_ f: @Sendable (Int) async -> Int, _ n: Int) async -> Int { await f(n &+ 2) }
// witness and vtable dispatch
@inline(never) public func callWitness<T: P>(_ p: T, _ n: Int) async throws -> Int { try await p.work(n) }
@inline(never) public func callExistential(_ p: any P, _ n: Int) async throws -> Int { try await p.work(n &+ 1) }
@inline(never) public func callMethod(_ c: C, _ n: Int) async -> Int { await c.meth(n &* 2) }

// two results in registers, and a float
@inline(never) public func pair(_ n: Int) async -> (Int, Double) { (n &+ 1, Double(n)) }
@inline(never) public func usePair(_ n: Int) async -> Double { let (a, d) = await pair(n); return d + Double(a) }
