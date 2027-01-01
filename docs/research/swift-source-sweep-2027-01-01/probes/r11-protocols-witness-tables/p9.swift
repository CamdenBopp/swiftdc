// Probe 9: which aggregate formals move the generic arguments away from where swiftdc puts them.
import CoreGraphics
public protocol Q { func q0() -> Int; func q1() -> Int; func q2() -> Int }
public protocol R { func r0() -> Int; func r1() -> Int; func r2() -> Int }
public protocol CBP: AnyObject { func c0() -> Int }
public protocol CB2: AnyObject { func d0() -> Int }
public final class K {}
public struct I32x2 { var a: Int32, b: Int32 }
public struct I8x2 { var a: Int8, b: Int8 }
public struct I32x3 { var a: Int32, b: Int32, c: Int32 }
public struct FI { var a: Float; var b: Int32 }
public struct BI { var a: Bool; var b: Int }
public struct U8x9 { var a: UInt8, b: UInt8, c: UInt8, d: UInt8, e: UInt8, f: UInt8, g: UInt8, h: UInt8, i: UInt8 }
public struct Empty {}
public struct IE { var a: Int; var e: Empty }
public struct DDI { var a: Double, b: Double; var c: Int }
public struct KS { var k: K }
public struct D1 { var a: Double }
public struct Nest { var d: D1; var e: D1 }
public struct OneF { var f: Float }
public enum EmptyE {}
public struct I16I16I32 { var a: Int16, b: Int16; var c: Int32 }
public struct Wrap<T> { var t: T }
public struct Phantom<T> {}
public struct EmptyHolder { var e: Empty; var f: Empty }

@inline(never) public func geI32x2<T: Q, U: R>(_ x: I32x2, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3000 }
@inline(never) public func geI8x2<T: Q, U: R>(_ x: I8x2, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3001 }
@inline(never) public func geI32x3<T: Q, U: R>(_ x: I32x3, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3002 }
@inline(never) public func geFI<T: Q, U: R>(_ x: FI, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3003 }
@inline(never) public func geBI<T: Q, U: R>(_ x: BI, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3004 }
@inline(never) public func geU8x9<T: Q, U: R>(_ x: U8x9, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3005 }
@inline(never) public func geIE<T: Q, U: R>(_ x: IE, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3006 }
@inline(never) public func geDDI<T: Q, U: R>(_ x: DDI, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3007 }
@inline(never) public func geTupDD<T: Q, U: R>(_ x: (Double, Double), _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3008 }
@inline(never) public func geTupID<T: Q, U: R>(_ x: (Int, Double), _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3009 }
@inline(never) public func geCRD<T: Q, U: R>(_ x: ClosedRange<Double>, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3010 }
@inline(never) public func geCGP<T: Q, U: R>(_ x: CGPoint, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3011 }
@inline(never) public func geCGR<T: Q, U: R>(_ x: CGRect, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3012 }
@inline(never) public func geCGS<T: Q, U: R>(_ x: CGSize, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3013 }
@inline(never) public func geKS<T: Q, U: R>(_ x: KS, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3014 }
@inline(never) public func geNest<T: Q, U: R>(_ x: Nest, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3015 }
@inline(never) public func geOneF<T: Q, U: R>(_ x: OneF, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3016 }
@inline(never) public func geEmptyE<T: Q, U: R>(_ x: EmptyE, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3017 }
@inline(never) public func geTupEmpty<T: Q, U: R>(_ x: (Empty, Int), _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3018 }
@inline(never) public func geOptD1<T: Q, U: R>(_ x: D1?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3019 }
@inline(never) public func geBool<T: Q, U: R>(_ x: Bool, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3020 }
@inline(never) public func geI16I16I32<T: Q, U: R>(_ x: I16I16I32, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3021 }
@inline(never) public func geGen<T: Q, U: R>(_ x: Wrap<Double>, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3022 }
@inline(never) public func geGenE<T: Q, U: R>(_ x: Wrap<Empty>, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3023 }
@inline(never) public func geSIMD2<T: Q, U: R>(_ x: SIMD2<Double>, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3024 }
@inline(never) public func gePhEmpty<T: Q, U: R>(_ x: Phantom<Int>, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3025 }
@inline(never) public func geF16<T: Q, U: R>(_ x: Float16, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3026 }
@inline(never) public func geCBP2<T: Q, U: R>(_ x: any CBP & CB2, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3027 }
@inline(never) public func geEmptyCls<T: Q, U: R>(_ x: EmptyHolder, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3028 }

// A generic struct's method reaches its parameter's table through Self's metadata.
public struct Box<T: R> { var t: T
    @inline(never) public func run() -> Int { t.r2() &+ 4000 } }
public struct Box2<T: Q, U: R> { var t: T; var u: U
    @inline(never) public func run() -> Int { t.q1() &+ u.r2() &+ 4001 } }

