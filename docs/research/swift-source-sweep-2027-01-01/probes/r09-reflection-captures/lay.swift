// Probe 2: stored-property layouts whose sizes need more than "a word each".
// Every struct ends in a sentinel `z: UInt8`, so z's offset shows the size the
// compiler gave the field before it.
import Foundation
public protocol LP { func p() }
public protocol LQ { func q() }
public protocol LCP: AnyObject { func c() }
public class LClass { public var n = 0; public init() {} }
public struct LEmpty {}
public enum LOne { case only }
public enum LErr: Error { case x, y }
public struct LPairIB { public var i: Int32; public var b: Bool }
public enum LMP { case a(LClass), b(LClass), c }
public enum LMP2 { case a(Int), b(String) }
public indirect enum LInd { case leaf, node(LInd, LInd) }

public struct L01 { public var a: Int.Type; public var z: UInt8 }
public struct L02 { public var a: LClass.Type; public var z: UInt8 }
public struct L03 { public var a: Any.Type; public var b: (any LP).Type; public var z: UInt8 }
public struct L04 { public var a: any LP; public var z: UInt8 }
public struct L05 { public var a: any LP & LQ; public var z: UInt8 }
public struct L06 { public var a: any LCP; public var z: UInt8 }
public struct L07 { public var a: AnyObject; public var b: Any; public var z: UInt8 }
public struct L09 { public var a: () -> Void; public var b: @convention(c) () -> Void; public var c: @convention(block) () -> Void; public var z: UInt8 }
public struct L10 { public var a: LPairIB?; public var z: UInt8 }
public struct L11 { public var a: Int??; public var z: UInt8 }
public struct L12 { public var a: Bool??; public var z: UInt8 }
public struct L13 { public var a: Unicode.Scalar?; public var z: UInt8 }
public struct L14 { public var a: String?; public var b: Character; public var c: Substring; public var d: [Int]?; public var z: UInt8 }
public struct L15 { public var a: LMP; public var b: LMP?; public var z: UInt8 }
public struct L16 { public var a: LMP2; public var z: UInt8 }
public struct L16b { public var a: LMP2?; public var z: UInt8 }
public struct L17 { public var a: LInd; public var b: LInd?; public var z: UInt8 }
public struct L18 { public weak var w: LClass?; public unowned var u: LClass; public unowned(unsafe) var uu: LClass; public var z: UInt8 }
public struct L19 { public var a: (Int8, Int32, Int8); public var z: UInt8 }
public struct L20 { public var p: UInt8; public var a: SIMD4<Float>; public var h: Float16; public var z: UInt8 }
public struct L22 { public var a: LEmpty; public var b: (); public var c: LOne; public var z: UInt8 }
public struct L23 { public var a: LOne?; public var z: UInt8 }
public struct L24 { public var a: AnyObject?; public var b: (any LP)?; public var c: (() -> Void)?; public var z: UInt8 }
public struct L26 { public var a: Never?; public var z: UInt8 }
public struct L28 { public var a: Range<Int>?; public var b: ClosedRange<Int8>; public var z: UInt8 }
public struct L29 { public var a: Result<Int, LErr>; public var z: UInt8 }
public struct L30 { public var a: Result<LClass, LErr>; public var z: UInt8 }
public struct L31 { public var a: Int8?; public var b: Int16?; public var c: Double?; public var z: UInt8 }
public struct L32 { public var a: Date; public var z: UInt8 }
public struct L33 { public let a: Int; public var z: UInt8 }
public struct L34 { public var a: LErr?; public var b: LErr??; public var z: UInt8 }
public struct L35 { public var a: UnsafeRawPointer?; public var b: UnsafeMutablePointer<Int>??; public var z: UInt8 }
public struct L36 { public var a: (any Error)?; public var b: any Error; public var z: UInt8 }
public struct L37 { public var a: CGPoint; public var b: CGRect?; public var c: NSRange; public var z: UInt8 }

public class LBase { public var a: Int8 = 0; public init() {} }
public class LMid: LBase { public var b: Int8 = 0; public var c: Int64 = 0 }
public class LLeaf: LMid { public var d: Bool = false; public weak var w: LBase?; public var e: Int16 = 0 }
public actor LActor { public var x: Int8 = 0; public var y: Int = 0; public init() {} }
public class LG<T> { public var t: T; public init(_ t: T) { self.t = t } }
public class LSub: LG<Int32> { public var q: Int8 = 0 }
public class LN: NSObject { public var a: Int8 = 0; public var b: Int = 0 }
public class LNSub: LN { public var c: Int8 = 0 }
