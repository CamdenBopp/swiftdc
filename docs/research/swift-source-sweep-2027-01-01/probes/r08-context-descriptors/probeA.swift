import Foundation

// Resilient superclass: JSONEncoder is an open Swift class in another image.
// ResSub's descriptor sets Class_HasResilientSuperclass; its vtable offset
// and generic argument offset are relative to runtime metadata bounds.
public class ResSub: JSONEncoder {
    var tag: Int = 7
    var other: Int = 9
    func own0() -> Int { tag }
    func own1() -> Int { other }
    func own2() -> Int { tag &+ other }
    @inline(never) public func caller() -> Int { own0() &+ own1() &+ own2() }
}

// Generic class with a key conformance: metadata holds T, U, then U: Hashable.
public class Gen<T, U: Hashable> {
    var t: T
    var u: U
    var n: Int = 0
    public required init(t: T, u: U) { self.t = t; self.u = u }
    @inline(never) public func useT() -> T { t }
    @inline(never) public func hashU() -> Int { u.hashValue }
    @inline(never) public func count() -> Int { n }
}

// Generic subclass of a generic class: own arguments after the base's.
public class GenSub<V>: Gen<V, Int> {
    var extra: V?
    @inline(never) public func useV() -> V? { extra }
}

// Native NSObject subclass: fields start after the isa word only.
public final class NSObj: NSObject {
    var x: Int = 3
    var y: Int = 4
    @inline(never) public func sum() -> Int { x &+ y }
}

// Fragile chain.
open class Base {
    var a: Int = 1
    public init() {}
    open func m0() -> Int { a }
    open func m1() -> Int { a &+ 1 }
}
public class Derived: Base {
    var b: Int = 2
    override open func m1() -> Int { b }
    open func m2() -> Int { a &+ b }
    @inline(never) public func call() -> Int { m0() &+ m1() &+ m2() }
}
