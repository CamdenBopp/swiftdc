// Probe 5: structs that are address-only for a reason their field sizes do not show
// (a weak reference, an unowned reference to an Objective-C object), and a noncopyable struct.
import Foundation
public final class K { public var n = 0; public init() {} }
public struct W { public weak var k: K?; public var n: Int }              // weak: address-only
public struct U { public unowned var k: K; public var n: Int }            // native unowned: loadable, ptr + i64
public struct UO { public unowned var o: NSObject; public var n: Int }    // unknown-refcounted unowned: address-only
public struct UU { public unowned(unsafe) var k: K; public var n: Int }   // ptr + i64
public struct NC: ~Copyable { public var a: Int; public var b: Int; deinit { _ = sink(a, 99) } }

@inline(never) public func sink(_ a: Int, _ b: Int) -> Int { a &* 3 &+ b }
@inline(never) public func takeW(_ w: W, _ k: Int) -> Int { sink(w.n, k) }
@inline(never) public func takeU(_ u: U, _ k: Int) -> Int { sink(u.n, k) }
@inline(never) public func takeUO(_ u: UO, _ k: Int) -> Int { sink(u.n, k) }
@inline(never) public func takeUU(_ u: UU, _ k: Int) -> Int { sink(u.n, k) }
@inline(never) public func takeNC(_ x: borrowing NC, _ k: Int) -> Int { sink(x.b, k) }
@inline(never) public func eatNC(_ x: consuming NC, _ k: Int) -> Int { sink(x.a, k) }
extension W { @inline(never) public func m(_ k: Int) -> Int { sink(n, k) } }
extension U { @inline(never) public func m(_ k: Int) -> Int { sink(n, k) } }
extension UO { @inline(never) public func m(_ k: Int) -> Int { sink(n, k) } }
extension NC { @inline(never) public borrowing func m(_ k: Int) -> Int { sink(b, k) } }
@inline(never) public func makeW(_ k: K, _ n: Int) -> W { W(k: k, n: n) }
@inline(never) public func makeU(_ k: K, _ n: Int) -> U { U(k: k, n: n) }
@inline(never) public func users(_ k: K, _ o: NSObject, _ n: Int) -> Int {
    let w = makeW(k, n), u = makeU(k, n &+ 1)
    let nc = NC(a: n, b: 61)
    return takeW(w, 51) &+ takeU(u, 52) &+ takeUO(UO(o: o, n: n), 53) &+ takeUU(UU(k: k, n: n), 54)
        &+ w.m(55) &+ u.m(56) &+ UO(o: o, n: n).m(57) &+ takeNC(nc, 58) &+ nc.m(59) &+ eatNC(nc, 60)
}
