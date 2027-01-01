// Probe 5/6: the same source with reflection names off
// (-Xfrontend -disable-reflection-names: every FieldRecord.FieldName is 0,
// GenReflection.cpp addField) and with reflection metadata off
// (-Xfrontend -disable-reflection-metadata: no field descriptor at all).
public enum Color { case red, green, blue }
public enum SP { case none; case some(Int); case other }
public struct P { public var a: Int32; public var b: Double; public var c: Int32 }
public class LBase { public var a: Int8 = 1; public var p: Int = 2; public init() {} }
public class LMid: LBase { public var b: Int8 = 3; public var c: Int64 = 4 }
public final class LLeaf: LMid { public var d: Bool = false; public var e: Int16 = 5 }
@inline(never) public func color(_ k: Int) -> Color { k > 3 ? .blue : .green }
@inline(never) public func isBlue(_ c: Color) -> Bool { c == .blue }
@inline(never) public func colorIndex(_ c: Color) -> Int { switch c { case .red: return 100; case .green: return 250; case .blue: return 300 } }
extension P { @inline(never) public func sum() -> Double { Double(a) + b + Double(c) } }
extension LLeaf {
    // True: p (inherited, +0x18) + c (inherited, +0x28) + e (own).
    @inline(never) public func mix() -> Int { p &+ Int(c) &+ Int(e) }
    // True: a (inherited from LBase, +0x10).
    @inline(never) public func first() -> Int8 { a }
    @inline(never) public func setAll(_ v: Int) { p = v; c = Int64(v); e = Int16(truncatingIfNeeded: v) }
}
extension LMid { @inline(never) public func base() -> Int { p &+ Int(b) } }
@inline(never) public func makeScaled(_ k: Int, _ j: Int) -> (Int) -> Int { { x in x &* k &- j } }
