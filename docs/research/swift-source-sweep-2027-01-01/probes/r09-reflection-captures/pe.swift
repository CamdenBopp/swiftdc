// Probe 7: constant returns of payload enums. Each function returns one case,
// so the bytes are immediates. The comments give the true case.
public final class Obj { public var n = 0; public init() {} }
public struct WeakBox { public weak var o: Obj? }
public enum Color { case red, green, blue }
public enum SP { case none; case some(Int); case other }          // 9 bytes: x0, w1
public enum SPP { case first; case obj(Obj); case last }           // 8 bytes, extra inhabitants
public enum MP { case x; case a(Obj); case y; case b(Obj) }        // 8 bytes, spare bits
public enum MT { case none; case i(Int); case other; case s(String) } // 17 bytes: x0, x1, w2
public enum Nest { case x; case w(Color); case y }                 // 1 byte
public enum Big { case empty; case four(Int, Int, Int, Int); case five(Int, Int, Int, Int, Int); case last } // 41 bytes, x8
public enum AO { case none; case w(WeakBox); case other }          // address-only, 9 bytes, returned through x8
public enum Tri { case a(Int8); case b(Int16); case c; case d }    // 3 bytes

@inline(never) public func spNone() -> SP { .none }
@inline(never) public func spOther() -> SP { .other }
@inline(never) public func spSome() -> SP { .some(7) }
@inline(never) public func sppFirst() -> SPP { .first }
@inline(never) public func sppLast() -> SPP { .last }
@inline(never) public func mpX() -> MP { .x }
@inline(never) public func mpY() -> MP { .y }
@inline(never) public func mtNone() -> MT { .none }
@inline(never) public func mtOther() -> MT { .other }
@inline(never) public func mtI() -> MT { .i(5) }
@inline(never) public func nestX() -> Nest { .x }
@inline(never) public func nestY() -> Nest { .y }
@inline(never) public func nestW() -> Nest { .w(.blue) }
@inline(never) public func bigEmpty() -> Big { .empty }
@inline(never) public func bigLast() -> Big { .last }
@inline(never) public func bigFour(_ a: Int) -> Big { .four(a, 2, 3, 4) }
@inline(never) public func bigFive(_ a: Int) -> Big { .five(a, 2, 3, 4, 5) }
@inline(never) public func aoNone() -> AO { .none }
@inline(never) public func aoOther() -> AO { .other }
@inline(never) public func triC() -> Tri { .c }
@inline(never) public func triD() -> Tri { .d }
@inline(never) public func triA() -> Tri { .a(1) }
@inline(never) public func optNil() -> Color? { nil }
@inline(never) public func optGreen() -> Color? { .green }
@inline(never) public func optSPNil() -> SP? { nil }
@inline(never) public func optSPOther() -> SP? { .other }
@inline(never) public func isOther(_ s: SP) -> Bool { if case .other = s { return true }; return false }
@inline(never) public func isY(_ m: MP) -> Bool { if case .y = m { return true }; return false }
@inline(never) public func nestIsY(_ m: Nest) -> Bool { if case .y = m { return true }; return false }
