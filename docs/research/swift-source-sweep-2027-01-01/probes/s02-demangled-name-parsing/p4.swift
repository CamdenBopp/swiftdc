// Probe 4
infix operator .+ : AdditionPrecedence
infix operator *> : AdditionPrecedence

private enum PE: Error { case a, b }
// fileprivate typed throws with a private error type. Returns y - x, throws .b when x == 0.
@inline(never) fileprivate func tpe(_ x: Int, _ y: Int) throws(PE) -> Int { if x == 0 { throw .b }; return y &- x }
// calls tpe(q, p)
@inline(never) public func callTpe(_ p: Int, _ q: Int) -> Int { (try? tpe(q, p)) ?? -1 }

// init accessor
public struct IA {
    private var _x: Int
    public var x: Int {
        @storageRestrictions(initializes: _x) init(v) { _x = v &+ 1 }
        get { _x }
        set { _x = newValue }
    }
    // self.x = b
    @inline(never) public init(a: Int, b: Int) { self.x = b }
}

public struct V2 { public var a: Int; public var b: Int
    // returns l.a - r.b
    @inline(never) public static func .+ (l: V2, r: V2) -> Int { l.a &- r.b }
    // returns l.b - r.a
    @inline(never) public static func *> (l: V2, r: V2) -> Int { l.b &- r.a }
    // returns l.a - r.a
    @inline(never) public static func ... (l: V2, r: V2) -> Int { l.a &- r.a }
}
public final class K4 {
    var v = V2(a: 1, b: 2)
    public init() {}
    // (p .+ v) + (v *> p) + (p ... v); self stays in x20
    @inline(never) public func ops(_ p: V2) -> Int { (p .+ v) &+ (v *> p) &+ (p ... v) }
}

public struct U {
    var s: Int
    @inline(never) public init(größe: Int, k: Int) { s = größe &- k }
    @inline(never) public init(_ x: Int, _ k: Int) { s = k &- x }
}
// U(größe: a, k: b).s + U(b, a).s
@inline(never) public func mkU(_ a: Int, _ b: Int) -> Int { U(größe: a, k: b).s &+ U(b, a).s }

// parameter pack then Int: returns k + 1
@inline(never) public func pk<each T>(_ t: repeat each T, k: Int) -> Int { k &+ 1 }
@inline(never) public func callPk(_ a: Int, _ b: Int) -> Int { pk(a, 2.5, k: b) }

// closure propagated into a specialization, the closure itself a generic specialization
@inline(never) func apply(_ f: (Int) -> Bool, _ x: Int, _ y: Int) -> Bool { var r = false; for i in 0..<y { r = r != f(x &+ i) }; return r }
@inline(never) func g<A: Comparable>(_ a: A, _ k: Int, _ j: Int) -> Bool { apply({ $0 > k && a == a }, j, k) }
// g(5, k, j)
@inline(never) public func useG(_ k: Int, _ j: Int) -> Bool { g(5, k, j) }

// Task closure and a nonisolated(nonsending) closure parameter
@inline(never) public func runN(_ f: nonisolated(nonsending) (Int, Int) async -> Int, _ k: Int) async -> Int { await f(k, 1) }
@inline(never) public func callRunN(_ k: Int, _ j: Int) async -> Int { await runN({ a, b in b &- a &+ j }, k) }
@inline(never) public func spawn(_ k: Int) -> Task<Int, Never> { Task { k &+ 1 } }
