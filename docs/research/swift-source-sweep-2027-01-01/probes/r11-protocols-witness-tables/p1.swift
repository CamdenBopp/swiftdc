// Probe 1: requirement ordering and kinds, base hops, associated conformances.
public protocol Base { func b0() -> Int }
public protocol Other { func o0() -> Int }
public protocol Child: Base, Other {
    associatedtype Item: Base
    associatedtype Plain
    func c0() -> Int
    var v: Int { get set }
    init(x: Int)
    static func s0() -> Int
    func a0() async -> Int
    subscript(i: Int) -> Int { get }
    func last(_ p: Plain) -> Int
}

@inline(never) public func callC0<T: Child>(_ t: T) -> Int { t.c0() }
@inline(never) public func callGetV<T: Child>(_ t: T) -> Int { t.v }
@inline(never) public func callSetV<T: Child>(_ t: inout T, _ n: Int) { t.v = n }
@inline(never) public func callModV<T: Child>(_ t: inout T, _ n: Int) { t.v += n }
@inline(never) public func callInit<T: Child>(_ x: Int) -> T { T(x: x) }
@inline(never) public func callS0<T: Child>(_ t: T.Type) -> Int { T.s0() }
@inline(never) public func callSub<T: Child>(_ t: T, _ i: Int) -> Int { t[i] }
@inline(never) public func callLast<T: Child>(_ t: T, _ p: T.Plain) -> Int { t.last(p) }
@inline(never) public func callB0<T: Child>(_ t: T) -> Int { t.b0() }
@inline(never) public func callO0<T: Child>(_ t: T) -> Int { t.o0() }
@inline(never) public func callItemB0<T: Child>(_ t: T, _ i: T.Item) -> Int { i.b0() }
@inline(never) public func callWhere<T: Child>(_ t: T, _ p: T.Plain) -> Int where T.Plain: Other { p.o0() &+ t.c0() }
@inline(never) public func callWhere2<T: Child, U: Other>(_ t: T, _ u: U, _ p: T.Plain) -> Int where T.Plain: Base { u.o0() &+ p.b0() }
@inline(never) public func callAsync<T: Child>(_ t: T) async -> Int { await t.a0() }

@inline(never) public func exBase(_ e: any Base) -> Int { e.b0() }
@inline(never) public func exComp(_ e: any Other & Base) -> Int { e.b0() &+ e.o0() }

public protocol CB: AnyObject { func k0() -> Int; func k1() -> Int }
@inline(never) public func exCB(_ e: any CB) -> Int { e.k1() }
@inline(never) public func genCB<T: CB>(_ t: T) -> Int { t.k1() }

extension Base { @inline(never) public func twice() -> Int { b0() &+ b0() } }
extension Child { @inline(never) public func viaBase() -> Int { b0() &+ c0() } }
