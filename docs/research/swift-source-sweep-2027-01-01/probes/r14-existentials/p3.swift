// Probe 3: what a witness call through an existential shows for its arguments and receiver.
public protocol Shape {
    func area(_ k: Int) -> Int
    func scale(_ f: Double) -> Int
    func mix(_ k: Int, _ f: Double) -> Int
    func nine(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int) -> Int
    func gen<T>(_ t: T, _ k: Int) -> Int
    func big() -> (Int, Int, Int, Int, Int)
    func name(_ s: String) -> Int
    var sides: Int { get set }
    init(n: Int)
    static func make(_ n: Int) -> Self
    static var count: Int { get }
}
public protocol Obj: AnyObject { func poke(_ k: Int) -> Int; func push(_ f: Double) -> Int; func two(_ a: Int, _ b: Int) -> Int; var w: Int { get } }
public final class Holder { var shape: any Shape; var obj: any Obj; var k: Int = 0; init(s: any Shape, o: any Obj) { shape = s; obj = o } 
  @inline(never) public func fieldCall(_ k: Int) -> Int { shape.area(k) }
  @inline(never) public func fieldObjCall(_ k: Int) -> Int { obj.poke(k) }
}
@inline(never) public func wDouble(_ s: any Shape, _ f: Double) -> Int { s.scale(f) }
@inline(never) public func wMix(_ s: any Shape, _ f: Double, _ k: Int) -> Int { s.mix(k, f) }
@inline(never) public func wNine(_ s: any Shape, _ k: Int) -> Int { s.nine(k, 2, 3, 4, 5, 6, 7) }
@inline(never) public func wGen(_ s: any Shape, _ k: Int) -> Int { s.gen(k, 9) }
@inline(never) public func wBig(_ s: any Shape) -> Int { s.big().4 }
@inline(never) public func wName(_ s: any Shape, _ t: String) -> Int { s.name(t) }
@inline(never) public func wGetter(_ k: Int, _ s: any Shape) -> Int { s.sides }
@inline(never) public func wSetter(_ s: inout any Shape, _ k: Int) { s.sides = k }
@inline(never) public func wInit(_ t: any Shape.Type, _ k: Int) -> any Shape { t.init(n: k) }
@inline(never) public func wStaticGet(_ t: any Shape.Type) -> Int { t.count }
@inline(never) public func wLocal(_ k: Int) -> Int { let s: any Shape = maker(k); return s.area(k) }
@inline(never) public func maker(_ k: Int) -> any Shape { Sq(n: k) }
@inline(never) public func generic<T: Shape>(_ t: T, _ k: Int) -> Int { t.area(k) }
@inline(never) public func openTo(_ s: any Shape, _ k: Int) -> Int { generic(s, k) }
@inline(never) public func cDouble(_ o: any Obj, _ f: Double) -> Int { o.push(f) }
@inline(never) public func cTwo(_ o: any Obj, _ k: Int) -> Int { o.two(k, 5) }
@inline(never) public func cGetter(_ k: Int, _ o: any Obj) -> Int { o.w }
@inline(never) public func cOpt(_ o: (any Obj)?, _ k: Int) -> Int { o?.poke(k) ?? 0 }
@inline(never) public func cCast(_ o: AnyObject, _ k: Int) -> Int { (o as? any Obj)?.poke(k) ?? 0 }
@inline(never) public func cCastClass(_ a: Any, _ k: Int) -> Int { (a as? Ob)?.w ?? k }
@inline(never) public func twoExist(_ a: any Shape, _ b: any Shape, _ k: Int) -> Int { a.area(k) &+ b.area(k) }
@inline(never) public func twoObj(_ a: any Obj, _ b: any Obj, _ k: Int) -> Int { a.poke(k) &+ b.poke(k) }
@inline(never) public func swapCall(_ a: any Shape, _ b: any Shape, _ k: Int) -> Int { (k > 0 ? a : b).area(k) }
@inline(never) public func objSwap(_ a: any Obj, _ b: any Obj, _ k: Int) -> Int { (k > 0 ? a : b).poke(k) }
public struct Sq: Shape { var n: Int
  public func area(_ k: Int) -> Int { n &* k }; public func scale(_ f: Double) -> Int { Int(f) &+ n }; public func mix(_ k: Int, _ f: Double) -> Int { k }
  public func nine(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int) -> Int { a &+ g }
  public func gen<T>(_ t: T, _ k: Int) -> Int { k }; public func big() -> (Int, Int, Int, Int, Int) { (n, n, n, n, n) }; public func name(_ s: String) -> Int { s.count }
  public var sides: Int { get { n } set { n = newValue } }; public init(n: Int) { self.n = n }; public static func make(_ n: Int) -> Sq { Sq(n: n) }; public static var count: Int { 1 } }
public final class Ob: Obj { public var w: Int = 3; public init() {}; public func poke(_ k: Int) -> Int { w &+ k }; public func push(_ f: Double) -> Int { Int(f) }; public func two(_ a: Int, _ b: Int) -> Int { a &+ b } }
