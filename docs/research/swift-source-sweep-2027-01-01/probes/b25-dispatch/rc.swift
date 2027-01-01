// Probe 4: a client of the resilient library RK.
import RK
public class Sub: Base {                      // resilient superclass: vtable offset is not constant
    public override func g(_ x: Int) -> Int { return x &+ 20 }
    public func own(_ x: Int) -> Int { return x &+ 21 }
    // super.f: metadata accessor for RK.Base, lookup for RK.Base, descriptor of Base.f => Base.f
    @inline(never) public func superF(_ x: Int) -> Int { return super.f(x) }
    // inherited method on self: dispatch thunk of RK.Base.f, self in x20
    @inline(never) public func inherited(_ x: Int) -> Int { return f(x) &+ g(x) &+ level }
    // own new method on self: slot at a run-time offset
    @inline(never) public func callsOwn(_ x: Int) -> Int { return own(x) }
    @inline(never) public func viaType(_ x: Int) -> Int { return type(of: self).make(x) }
}
public class SubSub: Sub {                    // immediate superclass is in this image
    // super.f: metadata accessor for RC.Sub, lookup for RK.Base => Base.f (Sub has no override of f)
    @inline(never) public func superF2(_ x: Int) -> Int { return super.f(x) }
    // super.g: lookup for RK.Base with Sub's metadata => Sub.g (Sub overrides g)
    @inline(never) public func superG2(_ x: Int) -> Int { return super.g(x) }
    // super.own: Sub's own method, Sub not resilient here
    @inline(never) public func superOwn(_ x: Int) -> Int { return super.own(x) }
}
public class SubMid: Mid {
    // super.f: metadata accessor for RK.Mid, lookup for RK.Base, descriptor Base.f => Mid.f, NOT Base.f
    @inline(never) public func superF3(_ x: Int) -> Int { return super.f(x) }
    // super.h: accessor for RK.Mid, lookup for RK.Mid, descriptor Mid.h => Mid.h
    @inline(never) public func superH3(_ x: Int) -> Int { return super.h(x) }
}
@inline(never) public func onKitParam(_ b: Base, _ x: Int) -> Int { return b.g(x) }
@inline(never) public func onSubParam(_ s: Sub, _ x: Int) -> Int { return s.own(x) &+ s.g(x) }
@inline(never) public func onKitMeta(_ t: Base.Type, _ x: Int) -> Int { return t.make(x) }
@inline(never) public func onProbe(_ p: any Probe, _ x: Int) -> Int { return p.sample(x) &+ p.width }
@inline(never) public func onGenericProbe<T: Probe>(_ p: T, _ x: Int) -> Int { return p.sample(x) &+ T.zero() }
@inline(never) public func callsTunable(_ x: Int) -> Int { return tunable(x) }
