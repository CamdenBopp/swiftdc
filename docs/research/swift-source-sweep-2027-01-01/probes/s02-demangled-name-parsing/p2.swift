// Probe 2: markers, isolation, private names, raw identifiers at call sites.
public actor A { var v = 0; public init() {} }

// sync, isolated parameter. a in x0, x in x1, y in x2. Returns y - x.
@inline(never) public func iso(_ a: isolated A, _ x: Int, _ y: Int) -> Int { y &- x }
// sending Int then Int. Returns y - x.
@inline(never) public func snd(_ x: sending Int, _ y: Int) -> Int { y &- x }
// main-actor function. Returns y - x.
@MainActor @inline(never) public func ma(_ x: Int, _ y: Int) -> Int { y &- x }
// nonisolated(nonsending): implicit isolation first. Returns y - x.
@inline(never) nonisolated(nonsending) public func nn(_ x: Int, _ y: Int) async -> Int { y &- x }
// calls nn(p, q): the isolation (nil) is passed before p and q
@inline(never) public func callNN(_ p: Int, _ q: Int) async -> Int { await nn(q, p) &+ 1 }
// calls iso(a, q, p)
@inline(never) public func callIso(_ a: isolated A, _ p: Int, _ q: Int) -> Int { iso(a, q, p) &+ 1 }

// raw identifiers at call sites
// returns b - a
@inline(never) public func `f (x) -> y`(_ a: Int, _ b: Int) -> Int { b &- a }
// returns x + 7
@inline(never) public func `g (a, b, c) -> d`(_ x: Int) -> Int { x &+ 7 }
// returns x * 3
@inline(never) public func `h(Swift.Int, Swift.Int, Swift.Int) -> Swift.Int is odd`(_ x: Int) -> Int { x &* 3 }
// f(r, q) + g(p) + h(q)
@inline(never) public func callRaw(_ p: Int, _ q: Int, _ r: Int) -> Int {
    `f (x) -> y`(r, q) &+ `g (a, b, c) -> d`(p) &+ `h(Swift.Int, Swift.Int, Swift.Int) -> Swift.Int is odd`(q)
}

private struct PS {
    var a: Int; var b: Int
    // returns y - x
    @inline(never) static func mk(_ x: Int, _ y: Int) -> Int { y &- x }
    @inline(never) init(p: Int, q: Int) { a = q &* 5; b = p }
    // returns a - k
    @inline(never) func im(_ k: Int) -> Int { a &- k }
}
public struct GG<T> { public var t: T }
extension GG where T == Int {
    // returns y - x
    @inline(never) public static func sm(_ x: Int, _ y: Int) -> Int { y &- x }
}
public final class K {
    var v = 3
    public init() {}
    // PS.mk(x, v) + PS(p: x, q: v).a ; self is in x20 throughout
    @inline(never) public func use(_ x: Int) -> Int { PS.mk(x, v) &+ PS(p: x, q: v).a }
    // GG<Int>.sm(x, v)
    @inline(never) public func use2(_ x: Int) -> Int { GG<Int>.sm(x, v) &+ v }
    // PS(p: x, q: v).im(v)
    @inline(never) public func use3(_ x: Int) -> Int { PS(p: x, q: v).im(x) &+ v }
}

public protocol Q { subscript(i: Int) -> Int { get set } }
public struct QS: Q {
    var base = 0
    public init() {}
    public subscript(i: Int) -> Int {
        @inline(never) get { base &+ i }
        @inline(never) set { base = newValue &- i }
    }
}
// closure in default argument, closure in variable initializer
@inline(never) public func da(_ f: (Int, Int) -> Int = { a, b in b &- a }, k: Int) -> Int { f(k, 1) }
public let gv: (Int, Int) -> Int = { a, b in b &- a &+ 2 }
// @Sendable, global actor closure returned
@inline(never) public func mkS(_ k: Int) -> @Sendable @MainActor (Int, Int) -> Int { { a, b in b &- a &+ k } }
// @convention(c) result and parameter: one word each. Returns k.
@inline(never) public func cc(_ f: @convention(c) (Int) -> Int, _ k: Int) -> Int { k &+ f(1) }
// metatype and empty tuple parameters: returns k
@inline(never) public func mt(_ u: (), _ t: K.Type, _ k: Int) -> Int { k &+ 9 }
