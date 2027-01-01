// Probe 3: a resilient library (library evolution on).
open class Base {
    public init() {}
    open func f(_ x: Int) -> Int { return x &+ 1 }
    open func g(_ x: Int) -> Int { return x &+ 2 }
    open class func make(_ x: Int) -> Int { return x &+ 3 }
    open var level: Int { return 4 }
}
open class Mid: Base {
    open override func f(_ x: Int) -> Int { return x &+ 10 }
    open func h(_ x: Int) -> Int { return x &+ 11 }
}
public protocol Probe { func sample(_ x: Int) -> Int; static func zero() -> Int; var width: Int { get } }
public dynamic func tunable(_ x: Int) -> Int { return x &+ 40 }
// inside the library: plain vtable calls on its own classes
@inline(never) public func inKit(_ b: Base, _ x: Int) -> Int { return b.f(x) &+ b.level }
