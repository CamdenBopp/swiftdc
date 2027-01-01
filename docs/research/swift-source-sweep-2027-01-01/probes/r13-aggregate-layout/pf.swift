public actor Counter { var n: Int = 0; var m: Int8 = 1
  @inline(never) public func bump(_ k: Int) -> Int { n &+= k; return n &+ 53 }
  @inline(never) public func getM() -> Int { Int(m) &+ 59 }
}
public class Base0 { var z: Int = 5 }
public actor Sub2 { var q: Int = 7
  @inline(never) public func getQ() -> Int { q &+ 61 }
}
public struct W2 { var u: UInt64; var r: Range<Int> }
@inline(never) public func mkW2(_ x: Int) -> W2 { W2(u: UInt64(truncatingIfNeeded: x &+ 1), r: x..<(x &+ 9)) }
@inline(never) public func useW2(_ x: Int) -> Int { let w = mkW2(x); return w.r.lowerBound &- Int(truncatingIfNeeded: w.u) }
@inline(never) public func useW2u(_ x: Int) -> Int { let w = mkW2(x); return Int(truncatingIfNeeded: w.u) &+ 67 }
public struct RS { var a: Int; var b: Int; var r: ClosedRange<Int8>
  @inline(never) public func f(_ k: Int) -> Int { a &- b &* k }
  @inline(never) public var g: Int { a &- b &* 71 }
}
public struct SS { var lo: Int32; var r: ClosedRange<Int8>
  @inline(never) public func f(_ k: Int) -> Int { Int(lo) &- k &* 73 }
  @inline(never) public func h(_ k: Int) -> Int { Int(r.upperBound) &- k &* 79 }
}
