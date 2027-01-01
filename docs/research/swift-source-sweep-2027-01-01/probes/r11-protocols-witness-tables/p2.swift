// Probe 2: conditional conformance, generic type arguments, existential argument placement, base hops past non-table bases.
import Foundation
public protocol Q { func q0() -> Int; func q1() -> Int }
public protocol R { func r0() -> Int; func r1() -> Int; func r2() -> Int }
public protocol P { func p0() -> Int }
@objc public protocol OB { func ob() }
// Bases: an ObjC protocol and Sendable take no table; R then Q are words 1 and 2 in canonical order (Q before R by name).
public protocol Kid: OB, Sendable, R, Q { func k0() -> Int }

public struct Pair<T, U> { var t: T; var u: U }
extension Pair: P where T: Q, U: R {
    @inline(never) public func p0() -> Int { t.q1() &+ u.r2() }
}
public struct Wrap<T> { var t: T }
extension Wrap: P where T: P { public func p0() -> Int { t.p0() &+ 1 } }

public final class Gauge<M: Q> {
    var m: M
    init(m: M) { self.m = m }
    @inline(never) public func read() -> Int { m.q1() }
}
public struct Box<T: R> {
    var t: T
    @inline(never) public func run() -> Int { t.r2() }
}
public enum Opt<T: R> { case some(T), none
    @inline(never) public func run() -> Int { if case .some(let t) = self { return t.r1() }; return 0 }
}

@inline(never) public func kidQ<T: Kid>(_ t: T) -> Int { t.q1() }
@inline(never) public func kidR<T: Kid>(_ t: T) -> Int { t.r2() }
@inline(never) public func kidK<T: Kid>(_ t: T) -> Int { t.k0() }

@inline(never) public func exAfterString(_ s: String, _ e: any R) -> Int { e.r2() &+ s.utf8.count }
@inline(never) public func exTwo(_ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func exSwap(_ a: any Q, _ b: any R) -> Int { b.r1() &+ a.q0() }
@inline(never) public func exInout(_ a: inout any R) -> Int { a.r1() }
@inline(never) public func exOpt(_ a: (any R)?) -> Int { a?.r1() ?? 0 }
@inline(never) public func exGenericMix<T: Q>(_ t: T, _ b: any R) -> Int { t.q1() &+ b.r2() }

public protocol KQ: Q { func kq() -> Int }
@inline(never) public func exInherit(_ e: any KQ & R) -> Int { e.q1() &+ e.r2() &+ e.kq() }

struct SQ: Q { func q0() -> Int { 1 }; func q1() -> Int { 2 } }
struct SR: R { func r0() -> Int { 1 }; func r1() -> Int { 2 }; func r2() -> Int { 3 } }
@inline(never) public func usePair() -> Int { let p: any P = Pair(t: SQ(), u: SR()); return p.p0() }
@inline(never) public func useWrap() -> Int { let p: any P = Wrap(t: Wrap(t: Pair(t: SQ(), u: SR()))); return p.p0() }
