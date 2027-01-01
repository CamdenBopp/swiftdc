import Foundation

// Plain hierarchy: Sub inherits f/g slots from Base and adds h/k.
open class Base {
    public var a: Int = 1
    public init() {}
    open func f() -> Int { a }
    open func g(_ x: Int) -> Int { x &+ a }
    open class func make() -> Int { 40 }
}
open class Sub: Base {
    public var b: Int = 2
    open override func f() -> Int { b }
    open func k() -> Int { 7 }
    // inherited slot g (Base's), overridden slot f (Base's), own slot k
    @inline(never) open func callInherited() -> Int { g(3) }
    @inline(never) open func callOverridden() -> Int { f() }
    @inline(never) open func callOwn() -> Int { k() }
    @inline(never) open func callClass() -> Int { type(of: self).make() }
}
// Packing: the subclass field starts at the superclass size, not its stride.
open class Small { public var c: Int8 = 1; public init() {} }
open class Packed: Small {
    public var d: Int8 = 2
    public var e: Int = 3
    @inline(never) open func readD() -> Int8 { d }
    @inline(never) open func readE() -> Int { e }
}
// Generic ancestry.
open class GBase<T> {
    public var t: T
    public init(_ t: T) { self.t = t }
    open func get() -> T { t }
}
open class GSub<U>: GBase<U> {
    public var u: U
    public init(_ t: U, _ u: U) { self.u = u; super.init(t) }
    open func mine() -> U { u }
    @inline(never) open func callMine() -> U { mine() }
    @inline(never) open func callGet() -> U { get() }
}
open class Concrete: GBase<Int8> {
    public var z: Int = 9
    open func zed() -> Int { z }
    @inline(never) open func readZ() -> Int { z }
    @inline(never) open func callZed() -> Int { zed() }
    @inline(never) open func callGet() -> Int8 { get() }
}
// ObjC ancestry.
open class ObjSub: NSObject {
    public var n: Int = 5
    public var m: Int = 6
    open func bump() -> Int { n &+ 1 }
    @inline(never) open func readN() -> Int { n }
    @inline(never) open func readM() -> Int { m }
    @inline(never) open func callBump() -> Int { bump() }
}
// Default actor storage precedes the first stored property.
public actor Counter {
    var n: Int = 0
    var q: Int = 1
    public init() {}
    @inline(never) public func readQ() -> Int { q }
}
// Caller through a parameter.
@inline(never) public func viaParam(_ s: Sub) -> Int { s.g(5) &+ s.k() &+ s.f() }
@inline(never) public func viaObj(_ s: ObjSub) -> Int { s.bump() &+ s.m }
