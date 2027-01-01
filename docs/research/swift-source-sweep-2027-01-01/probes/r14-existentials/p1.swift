// Probe 1: opaque, composition, inherited, class-bound, metatype existentials.
public protocol Shape { func area(_ k: Int) -> Int; var sides: Int { get }; static func make(_ n: Int) -> Self; mutating func grow(_ by: Int) }
public protocol Named { var tag: Int { get } }
public protocol Solid: Shape { func volume() -> Int }
public protocol Obj: AnyObject { func poke(_ k: Int) -> Int; var weight: Int { get set } }
public protocol Obj2: AnyObject { func prod() -> Int }
open class Base { public init() {} ; open func base() -> Int { 1 } }
public protocol Sub: Base { func sub() -> Int }
public protocol Bag<Element> { associatedtype Element; func first() -> Element; func count(_ k: Int) -> Int }

@inline(never) public func opaqueCall(_ s: any Shape, _ k: Int) -> Int { s.area(k) }
@inline(never) public func opaqueSecond(_ k: Int, _ s: any Shape) -> Int { s.area(k) &+ s.sides }
@inline(never) public func compCall(_ s: any Shape & Named, _ k: Int) -> Int { s.area(k) &+ s.tag }
@inline(never) public func inheritedCall(_ s: any Solid, _ k: Int) -> Int { s.area(k) &+ s.volume() }
@inline(never) public func sendableComp(_ s: any Shape & Sendable, _ k: Int) -> Int { s.area(k) }
@inline(never) public func classCall(_ o: any Obj, _ k: Int) -> Int { o.poke(k) }
@inline(never) public func classSecond(_ k: Int, _ o: any Obj, _ j: Int) -> Int { o.poke(k) &+ j }
@inline(never) public func classComp(_ o: any Obj & Obj2, _ k: Int) -> Int { o.poke(k) &+ o.prod() }
@inline(never) public func classSet(_ o: any Obj, _ k: Int) { o.weight = k }
@inline(never) public func superCall(_ o: any Sub, _ k: Int) -> Int { o.sub() &+ o.base() &+ k }
@inline(never) public func superComp(_ o: any Base & Obj, _ k: Int) -> Int { o.poke(k) &+ o.base() }
@inline(never) public func anyObjectThen(_ o: AnyObject, _ k: Int) -> Int { k &+ 1 }
@inline(never) public func metaCall(_ t: any Shape.Type, _ k: Int) -> any Shape { t.make(k) }
@inline(never) public func metaThen(_ t: any Shape.Type, _ k: Int) -> Int { k &+ 2 }
@inline(never) public func protoMetaThen(_ t: (any Shape).Type, _ k: Int) -> Int { k &+ 3 }
@inline(never) public func classMetaThen(_ t: any Obj.Type, _ k: Int) -> Int { k &+ 4 }
@inline(never) public func inoutCall(_ s: inout any Shape, _ k: Int) { s.grow(k) }
@inline(never) public func optCall(_ s: (any Shape)?, _ k: Int) -> Int { s?.area(k) ?? k }
@inline(never) public func bagCall(_ b: any Bag<Int>, _ k: Int) -> Int { b.first() &+ b.count(k) }
@inline(never) public func bagAny(_ b: any Bag, _ k: Int) -> Int { b.count(k) }
@inline(never) public func errThen(_ e: any Error, _ k: Int) -> Int { k &+ 5 }
@inline(never) public func anyThen(_ a: Any, _ k: Int) -> Int { k &+ 6 }
@inline(never) public func retOpaque(_ k: Int) -> any Shape { Sq(n: k) }
@inline(never) public func retClass(_ k: Int) -> any Obj { Ob(w: k) }
@inline(never) public func castAny(_ a: Any) -> Int { (a as? any Shape)?.sides ?? -1 }
@inline(never) public func reassign(_ s: inout any Shape, _ t: any Shape, _ k: Int) -> Int { s = t; return s.area(k) }
public struct Sq: Shape, Named { var n: Int; public func area(_ k: Int) -> Int { n &* k }; public var sides: Int { 4 }; public static func make(_ n: Int) -> Sq { Sq(n: n) }; public mutating func grow(_ by: Int) { n &+= by }; public var tag: Int { n } }
public struct Big: Shape { var a: Int, b: Int, c: Int, d: Int; public func area(_ k: Int) -> Int { a &* k &+ d }; public var sides: Int { b }; public static func make(_ n: Int) -> Big { Big(a: n, b: n, c: n, d: n) }; public mutating func grow(_ by: Int) { d &+= by } }
public final class Ob: Obj { public var weight: Int; init(w: Int) { weight = w }; public func poke(_ k: Int) -> Int { weight &+ k } }
@inline(never) public func retBig(_ k: Int) -> any Shape { Big(a: k, b: 1, c: 2, d: 3) }
