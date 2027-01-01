public protocol P { func p() -> Int }
public class A { var a: Int64 = 1; var b: Int8 = 2; var name: String = "x" }
public final class B: A { var c: Int8 = 3
  @inline(never) public func sum() -> Int { Int(a) &+ Int(c) &+ 43 }
  @inline(never) public func setA(_ v: Int64) { a = v }
  @inline(never) public func nameCount() -> Int { name.utf8.count &+ 47 }
}
public struct GG<T> { var a: Int; var t: T
  @inline(never) public func selfType() -> GG<T>.Type { GG<T>.self }
  @inline(never) public func isType(_ o: Any.Type) -> Bool { o == GG<T>.self }
  @inline(never) public func elem() -> T.Type { T.self }
  @inline(never) public func addr(_ k: Int) -> Int { unsafeBitCast(GG<T>.self as Any.Type, to: Int.self) &+ k }
}
public struct HF { var x: Double; var y: Double; var e: any P }
public struct Vec { var x: Double; var y: Double
  @inline(never) public func q(_ h: HF, _ z: Double) -> Double { z * x }
  @inline(never) public func r(_ h: HF, _ z: Double) -> Double { z - y }
}
