import Foundation

public struct GG<T> { var a: Int; var t: T
  @inline(never) public func size() -> Int { MemoryLayout<T>.size &+ 11 }
  @inline(never) public var stride: Int { MemoryLayout<T>.stride &+ 13 }
  @inline(never) public func plus(_ k: Int) -> Int { MemoryLayout<T>.size &+ k }
}
public struct GV<T> { var x: Double; var y: Double; var t: T
  @inline(never) public func sz(_ k: Double) -> Double { Double(MemoryLayout<T>.size) + k }
}
public class Base<T> { var t: T; init(_ t: T) { self.t = t } }
public final class Sub<T>: Base<T> { var n: Int = 17
  @inline(never) public func getN() -> Int { n &+ 19 }
}
public final class NS: NSObject { var a: Int = 1; var b: Int = 2
  @inline(never) public func getB() -> Int { b &+ 23 }
}
public struct P2 { var a: Int; var b: Int }
public struct M2 { var a: Int32; var b: Int32 }
public struct D2 { var i: Int; var d: Double }
public struct W1 { var d: Double; var c: CGFloat }
@inline(never) public func mkP2(_ x: Int) -> P2 { P2(a: x &+ 1, b: x &* 3) }
@inline(never) public func mkM2(_ x: Int32) -> M2 { M2(a: x &+ 1, b: x &* 3) }
@inline(never) public func mkD2(_ x: Int) -> D2 { D2(i: x &+ 1, d: 2.5) }
@inline(never) public func mkW1(_ x: Double) -> W1 { W1(d: x + 1, c: CGFloat(x * 3)) }
@inline(never) public func useP2(_ x: Int) -> Int { let p = mkP2(x); return p.a &- p.b }
@inline(never) public func useM2(_ x: Int32) -> Int32 { let p = mkM2(x); return p.b &- p.a }
@inline(never) public func useD2(_ x: Int) -> Double { let p = mkD2(x); return p.d + Double(p.i) }
@inline(never) public func useW1(_ x: Double) -> Double { let w = mkW1(x); return Double(w.c) - w.d }
@inline(never) public func tup(_ x: Int) -> (Int, Bool, Int8) { (x &+ 29, x > 3, 7) }
@inline(never) public func many(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                _ i: Int8, _ j: Int8, _ k: Int) -> Int { Int(i) &+ Int(j) &* 3 &+ k &* 5 &+ a }
@inline(never) public func callMany(_ x: Int) -> Int { many(x, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11) }
@inline(never) public func genericLocal<T>(_ x: T, _ f: (T) -> T) -> T { let y = f(x); return f(y) }
public final class Two { var a: Int = 1; var b: Int = 2; var s: P2 = P2(a: 3, b: 4); var m: M2 = M2(a: 5, b: 6)
  @inline(never) public func copy(from o: Two) { a = o.a; b = o.b }
  @inline(never) public func getSB() -> Int { s.b &+ 31 }
  @inline(never) public func setSB(_ v: Int) { s.b = v }
  @inline(never) public func getMB() -> Int32 { m.b &+ 37 }
}
public struct F3 { var a: Bool; var b: Bool; var c: Bool
  @inline(never) public func pick(_ x: Int, _ y: Int) -> Int { b ? x : y }
}
public struct B1 { var flag: Bool
  @inline(never) public func pick(_ x: Int, _ y: Int) -> Int { flag ? x &+ 41 : y }
}
public enum Dir { case n, s, e, w }
public struct E1 { var d: Dir; var k: Int8
  @inline(never) public func isS(_ x: Int) -> Int { d == .s ? x : Int(k) }
}
