// Probe 1: in-module class and witness dispatch. True behaviour is in each comment.
public class Base {
    public var tag: Int = 1
    public init() {}
    public func f(_ x: Int) -> Int { return x + 1 }          // slot 0 after accessors
    public func g(_ x: Int) -> Int { return x + 2 }
    public class func make(_ x: Int) -> Int { return x + 3 }
    @inline(never) public func callsOwn(_ x: Int) -> Int { return f(x) + g(x) }   // two virtual calls on self
    @inline(never) public func callsType(_ x: Int) -> Int { return type(of: self).make(x) } // class method via isa
}
public class Mid: Base {
    public override func f(_ x: Int) -> Int { return x + 10 }
    public func h(_ x: Int) -> Int { return x + 11 }
    // self is Mid: f is an inherited slot overridden here, g an inherited slot not overridden, h Mid's own
    @inline(never) public func midCalls(_ x: Int) -> Int { return f(x) + g(x) + h(x) }
    @inline(never) public func midSuper(_ x: Int) -> Int { return super.f(x) + super.g(x) } // direct Base.f, Base.g
}
public final class Leaf: Mid {
    public override func g(_ x: Int) -> Int { return x + 20 }
    public override func h(_ x: Int) -> Int { return x + 21 }
}
public class Other {
    public init() {}
    public func p(_ x: Int) -> Int { return x + 30 }
    public func q(_ x: Int) -> Int { return x + 31 }
}
// param dispatch: b.f is Base's slot; receiver may be Mid or Leaf
@inline(never) public func onParam(_ b: Base, _ x: Int) -> Int { return b.f(x) }
@inline(never) public func onMidParam(_ m: Mid, _ x: Int) -> Int { return m.f(x) &+ m.g(x) &+ m.h(x) }
// inout: x0 is the address of the variable, not the object
@inline(never) public func onInout(_ b: inout Base, _ x: Int) -> Int { return b.g(x) }
// metatype: x0 is the metadata; one load
@inline(never) public func onMeta(_ t: Base.Type, _ x: Int) -> Int { return t.make(x) }
// inout metatype: x0 is the address of a metatype; [x0] is metadata, [[x0]+slot] a CLASS method slot
@inline(never) public func onInoutMeta(_ t: inout Base.Type, _ x: Int) -> Int { return t.make(x) }
@inline(never) public func onOptional(_ b: Base?, _ x: Int) -> Int { return b?.g(x) ?? 0 }
@inline(never) public func producer() -> Base { return Mid() }
@inline(never) public func onResult(_ x: Int) -> Int { return producer().g(x) }
// a struct that wraps one class reference: x0 is the Other object, not a Wrap
public struct Wrap { public var o: Other }
@inline(never) public func onWrap(_ w: Wrap, _ x: Int) -> Int { return w.o.q(x) }
@inline(never) public func wrapProducer() -> Wrap { return Wrap(o: Other()) }
@inline(never) public func onWrapResult(_ x: Int) -> Int { return wrapProducer().o.q(x) }
// speculative devirtualization candidate at -O
@inline(never) public func spec(_ b: Base, _ x: Int) -> Int { return b.g(x) &* 3 }
@inline(never) public func specMid(_ m: Mid, _ x: Int) -> Int { return m.h(x) &* 5 }

public protocol P { func one(_ x: Int) -> Int; func two(_ x: Int) -> Int }
public protocol Q { func three(_ x: Int) -> Int }
public protocol R: AnyObject { func four(_ x: Int) -> Int }
@inline(never) public func onAnyP(_ p: any P, _ x: Int) -> Int { return p.two(x) }
// composition: tables are in canonical order (P then Q)
@inline(never) public func onQP(_ v: any Q & P, _ x: Int) -> Int { return v.three(x) &+ v.one(x) }
@inline(never) public func onR(_ r: any R, _ x: Int) -> Int { return r.four(x) }
@inline(never) public func generic<T: P>(_ t: T, _ x: Int) -> Int { return t.two(x) }
// source order Q, P; canonical requirement order is A: P, A: Q
@inline(never) public func generic2<T: Q & P>(_ t: T, _ x: Int) -> Int { return t.three(x) &+ t.one(x) }
public final class Box<T: P> { public var v: T; public init(_ v: T) { self.v = v } }
public class OpenBox<T: P> { public var v: T; public init(_ v: T) { self.v = v }
    @inline(never) public func use(_ x: Int) -> Int { return v.two(x) } }
// T and its P table can be fulfilled from the Box argument's metadata
@inline(never) public func fromBox<T: P, U: Q>(_ b: Box<T>, _ u: U, _ x: Int) -> Int { return b.v.one(x) &+ u.three(x) }
