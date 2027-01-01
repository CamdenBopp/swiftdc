// Probe 7: trailing metatype formals of a witness call, methods and async functions that take existentials.
public protocol Shape { func area(_ k: Int) -> Int; func reg(_ k: Int, _ t: Any.Type) -> Int; func only(_ t: Any.Type) -> Int }
public protocol Obj: AnyObject { func poke(_ k: Int) -> Int; func reg(_ k: Int, _ t: Any.Type) -> Int }
public var g1 = 0
@inline(never) public func sink(_ v: Int) { g1 &+= v }
@inline(never) public func generic<T: Shape>(_ t: T, _ k: Int, _ m: Any.Type) -> Int { t.area(k) }

@inline(never) public func wReg(_ s: any Shape, _ k: Int) -> Int { s.reg(k, Int.self) }
@inline(never) public func wOnly(_ s: any Shape) -> Int { s.only(String.self) }
@inline(never) public func cReg(_ o: any Obj, _ k: Int) -> Int { o.reg(k, Int.self) }
@inline(never) public func gReg<T: Shape>(_ t: T, _ k: Int) -> Int { t.reg(k, Int.self) }
@inline(never) public func openMeta(_ s: any Shape, _ k: Int) -> Int { generic(s, k, Int.self) }

public struct V { var a: Int, b: Int
  @inline(never) public func viaShape(_ s: any Shape, _ k: Int) -> Int { sink(k); return s.area(a) }
  @inline(never) public func viaObj(_ o: any Obj, _ k: Int) -> Int { sink(k); return o.poke(b) }
}
public final class C { var a: Int = 1
  @inline(never) public func viaShape(_ s: any Shape, _ k: Int) -> Int { sink(k); return s.area(a) }
  @inline(never) public func viaObj(_ o: any Obj, _ k: Int) -> Int { sink(k); return o.poke(a) }
  @inline(never) public func viaTwo(_ o: any Obj, _ p: any Obj, _ k: Int) -> Int { sink(k); return o.poke(a) &+ p.poke(a) }
}
@inline(never) public func asyncObj(_ o: any Obj, _ k: Int) async -> Int { sink(k); return o.poke(k) }
@inline(never) public func asyncShape(_ s: any Shape, _ k: Int) async -> Int { sink(k); return s.area(k) }
@inline(never) public func throwObj(_ o: any Obj, _ k: Int) throws -> Int { sink(k); return o.poke(k) }
@inline(never) public func sevenThenObj(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ o: any Obj, _ k: Int) -> Int { sink(k); return o.poke(g) }
@inline(never) public func forcedCast(_ a: Any) -> Int { (a as! any Shape).area(1) }
@inline(never) public func objCast(_ a: Any, _ k: Int) -> Int { (a as? any Obj)?.poke(k) ?? 0 }
