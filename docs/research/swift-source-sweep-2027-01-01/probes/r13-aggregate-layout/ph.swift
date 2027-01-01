public struct BigFlags { var pad0: Int; var pad1: Int; var pad2: Int; var pad3: Int
  var a: Bool; var b: Bool; var c: Int16; var d: Int32; var o: Int?; var p: Int8; var q: Int8
  @inline(never) public func both() -> Bool { a && b }
  @inline(never) public func sum() -> Int { Int(c) &+ Int(d) &+ 83 }
  @inline(never) public mutating func reset() { a = true; b = true; c = 7; d = 9 }
  @inline(never) public mutating func setAB() { a = true; b = false }
  @inline(never) public mutating func setPQ() { p = 3; q = 4 }
  @inline(never) public mutating func clear() { o = nil }
  @inline(never) public mutating func copyAB(_ x: BigFlags) { a = x.a; b = x.b }
  @inline(never) public mutating func copyPQ(_ x: BigFlags) { p = x.p; q = x.q }
  @inline(never) public func isDefault() -> Bool { a == false && b == false && c == 0 && d == 0 }
  @inline(never) public func eqABCD(_ x: BigFlags) -> Bool { a == x.a && b == x.b && c == x.c && d == x.d }
  @inline(never) public func pq() -> Int { Int(p) &* 256 &+ Int(q) }
}
public final class Flags { var a: Bool; var b: Bool; var c: Int16; var d: Int32; var e: Int; var f: Int
  @inline(never) public init() { a = true; b = true; c = 7; d = 9; e = 11; f = 13 }
  @inline(never) public init(_ x: Flags) { a = x.a; b = x.b; c = x.c; d = x.d; e = x.e; f = x.f }
}
