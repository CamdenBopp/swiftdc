// Probe 3: what a resume funclet may say about an awaited result.
public struct Two { public var a: Int; public var b: Int }
public struct Nest { public var t: Two; }           // two words, fields are not top-level
public struct Small { public var x: Int32; public var y: Int32 } // one word, two fields
public struct Mix { public var f: Float; public var n: Int }
public enum TE: Error { case code(Int) }
public final class Box { public var v: Int = 0; public init() {}
  @inline(never) public func load(_ k: Int) async -> Int { let r = await one(k); v &+= r; return v &+ k } }

@inline(never) public func one(_ n: Int) async -> Int { n &+ 1 }
@inline(never) public func optional(_ n: Int) async -> Int? { n > 0 ? n : nil }
@inline(never) public func flag(_ n: Int) async -> Bool { n > 4 }
@inline(never) public func byte(_ n: Int) async -> Int8 { Int8(truncatingIfNeeded: n) }
@inline(never) public func text(_ n: Int) async -> String { n > 0 ? "yes" : "no" }
@inline(never) public func nest(_ n: Int) async -> Nest { Nest(t: Two(a: n, b: n &* 2)) }
@inline(never) public func small(_ n: Int) async -> Small { Small(x: Int32(truncatingIfNeeded: n), y: 7) }
@inline(never) public func mix(_ n: Int) async -> Mix { Mix(f: Float(n), n: n &+ 1) }
@inline(never) public func tuple(_ n: Int) async -> (Int, Int) { (n, n &+ 1) }
@inline(never) public func typedPair(_ n: Int) async throws(TE) -> (Int, Int) { if n < 0 { throw .code(n) }; return (n, 1) }
@inline(never) public func typedFloat(_ n: Int) async throws(TE) -> Double { if n < 0 { throw .code(n) }; return 1.5 }
@inline(never) public func nothing(_ n: Int) async throws { if n < 0 { throw TE.code(n) } }

@inline(never) public func useOptional(_ n: Int) async -> Int { (await optional(n)) ?? -7 }
@inline(never) public func useFlag(_ n: Int) async -> Int { await flag(n) ? 11 : 22 }
@inline(never) public func useByte(_ n: Int) async -> Int { Int(await byte(n)) &+ 1 }
@inline(never) public func useText(_ n: Int) async -> Int { (await text(n)).utf8.count }
@inline(never) public func useNest(_ n: Int) async -> Int { let v = await nest(n); return v.t.b &- v.t.a }
@inline(never) public func useSmall(_ n: Int) async -> Int { let v = await small(n); return Int(v.y) &- Int(v.x) }
@inline(never) public func useMix(_ n: Int) async -> Int { let v = await mix(n); return v.n &+ Int(v.f) }
@inline(never) public func useTuple(_ n: Int) async -> Int { let v = await tuple(n); return v.1 &- v.0 }
@inline(never) public func useTypedPair(_ n: Int) async -> Int { do { let v = try await typedPair(n); return v.0 &+ v.1 } catch { if case .code(let c) = error { return c }; return 0 } }
@inline(never) public func useTypedFloat(_ n: Int) async -> Double { do { return try await typedFloat(n) &* 1 } catch { return -1 } }
@inline(never) public func useNothing(_ n: Int) async -> Int { do { try await nothing(n); return 1 } catch { return 2 } }
@inline(never) public func branchy(_ n: Int) async -> Int { let r: Int; if n > 3 { r = await one(n) } else { r = await one(n &* 5) }; return r &+ 100 }
@inline(never) public func looped(_ n: Int) async -> Int { var s = 0; for i in 0..<n { s &+= await one(i) }; return s }
@inline(never) public func chained(_ n: Int) async -> Int { await one(await one(n) &* 3) }
extension Double { static func &* (l: Double, r: Int) -> Double { l * Double(r) } }
