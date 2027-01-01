import RLib
// A class with a resilient superclass: its vtable and field offset vector are
// placed relative to `class metadata base offset for Kid` ($s...Mo).
open class Kid: RBase {
    public var b: Int = 5
    public var c: Int = 6
    public override init() { super.init() }
    open func own1() -> Int { b }
    open func own2() -> Int { c }
    open func own3(_ x: Int) -> Int { x }
    open override func f() -> Int { 9 }
    @inline(never) open func callOwn2() -> Int { own2() }
    @inline(never) open func callOwn3() -> Int { own3(4) }
    @inline(never) open func callBaseG() -> Int { g() }
    @inline(never) open func readC() -> Int { c }
}
open class GKid<U>: RGen<U> {
    public var u: U
    public init(_ t: U, _ u: U) { self.u = u; super.init(t) }
    open func mine() -> U { u }
    @inline(never) open func callMine() -> U { mine() }
}
// A grandchild in the same module: its parent is not resilient to it, but an ancestor is.
open class GrandKid: Kid {
    public var d: Int = 7
    open func own4() -> Int { d }
    @inline(never) open func callOwn4() -> Int { own4() }
    @inline(never) open func callOwn2Again() -> Int { own2() }
}
@inline(never) public func viaKid(_ k: Kid) -> Int { k.own2() &+ k.own1() }
