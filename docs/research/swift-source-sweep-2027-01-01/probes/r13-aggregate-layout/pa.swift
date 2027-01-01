import Foundation

public protocol P { func p() -> Int }
public protocol CP: AnyObject { func cp() -> Int }
public final class K { var v = 1 }

public struct Inner { var a: Int64; var b: Int8 }
public struct Outer { var i: Inner; var c: Int8 }
public struct TupTail { var t: (Int64, Int8); var c: Int8 }
public struct Empty {}
public struct WithEmpty { var e: Empty; var a: Int; var u: (); var b: Int8 }
public struct OptBool { var o: Bool?; var n: Int8 }
public enum Dir { case n, s, e, w }
public struct EnumPack { var d: Dir; var o: Dir?; var b: Bool; var oo: Dir?? }
public enum One { case only(Int) }
public enum SP { case some(Int), n1, n2 }
public enum MP { case a(Int), b(Int) }
public enum RefSP { case r(K), n1, n2 }
public struct HasOne { var w: One; var k: Int }
public struct HasSP { var e: SP; var k: Int }
public struct HasRefSP { var e: RefSP; var k: Int }
public struct HasMP { var e: MP; var k: Int }
public struct PrefixExist { var a: Int; var b: Int; var p: any P }
public struct PrefixClassExist { var a: Int; var c: any CP }
public struct G<T> { var a: Int; var t: T; var b: Int }
public struct HasG { var g: G<Int8>; var z: Int }
public struct Wide { var a: Int8; var w: Int128 }
public struct ForeignTail { var x: Double; var y: Double; var z: CGFloat
  @inline(never) public func g(_ k: Double) -> Double { z + k * y }
}
public struct ForeignDate { var a: Int; var d: Date; var b: Int }
public struct Fn { var f: (Int) -> Int; var k: Int }
public struct Weak { var a: Int; weak var k: K?; var b: Int }
public struct Unowned { var a: Int; unowned var k: K; var b: Int }
public struct OptStruct { var o: Inner?; var c: Int8 }
public struct BoolStruct { var f: Bool }
public struct OptBS { var o: BoolStruct?; var n: Int8 }
public struct Vec { var x: Double; var y: Double
  @inline(never) public func f(_ v: ForeignTail, _ z: Double) -> Double { v.z + z * x }
}

@inline(never) public func takeOne(_ w: One, _ j: Int) -> Int { switch w { case .only(let v): return v &- j } }
@inline(never) public func takeSP(_ e: SP, _ j: Int) -> Int { switch e { case .some(let v): return v &- j; default: return j } }
@inline(never) public func takeHasOne(_ s: HasOne, _ j: Int) -> Int { s.k &- j &* 3 }
@inline(never) public func takeHasSP(_ s: HasSP, _ j: Int) -> Int { s.k &- j &* 3 }
@inline(never) public func takeHasRefSP(_ s: HasRefSP, _ j: Int) -> Int { s.k &- j &* 3 }
@inline(never) public func takeHasMP(_ s: HasMP, _ j: Int) -> Int { s.k &- j &* 3 }
@inline(never) public func takeOuter(_ s: Outer, _ j: Int) -> Int { Int(s.c) &- j &* 3 }
@inline(never) public func takeOptBool(_ s: OptBool, _ j: Int) -> Int { Int(s.n) &- j &* 3 }
@inline(never) public func takeEnumPack(_ s: EnumPack, _ j: Int) -> Int { (s.b ? 5 : 6) &- j &* 3 }
@inline(never) public func takeFn(_ s: Fn, _ j: Int) -> Int { s.k &- j &* 3 }
@inline(never) public func takeUnowned(_ s: Unowned, _ j: Int) -> Int { s.b &- j &* 3 }
@inline(never) public func takeClassExist(_ s: PrefixClassExist, _ j: Int) -> Int { s.a &- j &* 3 }
@inline(never) public func takeWithEmpty(_ s: WithEmpty, _ j: Int) -> Int { Int(s.b) &- j &* 3 }
@inline(never) public func takeOptBS(_ s: OptBS, _ j: Int) -> Int { Int(s.n) &- j &* 3 }
@inline(never) public func takeWide(_ s: Wide, _ j: Int) -> Int { Int(s.a) &- j &* 3 }
@inline(never) public func takeHasG(_ s: HasG, _ j: Int) -> Int { s.z &- j &* 3 }
