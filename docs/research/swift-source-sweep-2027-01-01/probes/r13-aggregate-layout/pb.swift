import Foundation

public enum SP { case some(Int), n1, n2 }
public struct Inner { var a: Int64; var b: Int8 }
public class A { var a: Int64 = 1; var b: Int8 = 2 }
public class B: A { var c: Int8 = 3; var d: Int16 = 4
  @inline(never) public func getC() -> Int { Int(c) }
  @inline(never) public func getD() -> Int { Int(d) }
}
public final class CG { var n: Int = 1; var w: CGFloat = 2; var m: Int = 3; var p: CGPoint = CGPoint(x: 0, y: 0); var q: Int = 9
  @inline(never) public func getM() -> Int { m }
  @inline(never) public func getQ() -> Int { q }
  @inline(never) public func setQ(_ v: Int) { q = v }
}
public struct SCG { var n: Int; var w: CGFloat; var m: Int; var r: CGRect; var q: Int
  @inline(never) public func getQ() -> Int { q }
  @inline(never) public mutating func setQ(_ v: Int) { q = v }
}
public final class Holder {
  var o: Int? = nil
  var t: (Int64, Int8) = (1, 2)
  var e: SP = .n1
  var s: Inner = Inner(a: 1, b: 2)
  var ob: Bool? = nil
  @inline(never) public func setNil() { o = nil }
  @inline(never) public func set5() { o = 5 }
  @inline(never) public func setV(_ v: Int) { o = v }
  @inline(never) public func get() -> Int { o ?? 7 }
  @inline(never) public func setE(_ v: Int) { e = .some(v) }
  @inline(never) public func setEN() { e = .n2 }
  @inline(never) public func setS(_ v: Int8) { s.b = v }
  @inline(never) public func setOB() { ob = true }
  @inline(never) public func setOBnil() { ob = nil }
}
public struct Big { var x: Double; var y: Double; var r: CGRect }
public struct FT { var x: Double; var y: Double; var z: CGFloat }
public struct Vec { var x: Double; var y: Double
  @inline(never) public func h(_ b: Big, _ z: Double) -> Double { b.y + z * x }
  @inline(never) public func f(_ v: FT, _ z: Double) -> Double { v.z + z * x }
}
@inline(never) public func callF(_ v: Vec, _ t: FT) -> Double { v.f(t, 2.5) }
@inline(never) public func sink(_ p: UnsafePointer<Inner>) -> Int { Int(p.pointee.b) }
@inline(never) public func frameTest(_ a: Int64, _ b: Int8) -> Int { var i = Inner(a: a, b: b); return sink(&i) &+ 1 }
