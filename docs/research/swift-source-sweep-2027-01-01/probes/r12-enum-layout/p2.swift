// Battery: one empty-case constant return and one tag switch per layout strategy.
public final class C { public var x = 0; public init() {} }
public enum Dir { case n, e, s, w }

// Multi-payload, tag in common spare bits of two class pointers.
public enum MP1 { case a(C), b(C), e1, e2, e3 }
// Multi-payload, no common spare bits: extra tag byte (size 9).
public enum MP2 { case a(Int), b(C), e1, e2 }
// Multi-payload, sub-word payloads + tag byte (size 5): schema { i32, i8 }.
public enum MP3 { case a(Int32), b(UInt32), e1, e2 }
// Multi-payload, 16-byte payload + tag byte (size 17): { i64, i64, i8 } returned directly.
public enum MP4 { case a(Int, Int), b(Int, Int), e1, e2 }
// Multi-payload of Strings (tag in String spare bits).
public enum MP5 { case s(String), t(String), e1, e2 }
// Multi-payload Bool/UInt8 (size 2).
public enum MP6 { case a(Bool), b(UInt8), e1, e2 }
// Single payload, extra inhabitants of Bool.
public enum SP1 { case p(Bool), e1, e2, e3 }
// Single payload, extra inhabitants of a no-payload enum.
public enum SP2 { case p(Dir), e1, e2 }
// Single payload, pointer extra inhabitants.
public enum SP3 { case p(C), e1, e2 }
// Single payload Int: extra tag byte.
public enum SP4 { case p(Int), e1, e2 }
// Single payload String.
public enum SP5 { case p(String), e1, e2 }
// Single payload Int32 + tag (size 5): { i32, i8 }.
public enum SP6 { case p(Int32), e1, e2 }
// Empty-payload case becomes a no-payload case (GenEnum.cpp:6632).
public enum VP { case a, v(Void), b, c }
// No-payload first, payload later: payload cases get the low tags.
public enum Late { case e1, e2, p(Int), q(Int) }

@inline(never) public func mp1e1() -> MP1 { .e1 }
@inline(never) public func mp1e2() -> MP1 { .e2 }
@inline(never) public func mp1e3() -> MP1 { .e3 }
@inline(never) public func mp2e1() -> MP2 { .e1 }
@inline(never) public func mp2e2() -> MP2 { .e2 }
@inline(never) public func mp2a0() -> MP2 { .a(0) }
@inline(never) public func mp2a1() -> MP2 { .a(1) }
@inline(never) public func mp3e1() -> MP3 { .e1 }
@inline(never) public func mp3e2() -> MP3 { .e2 }
@inline(never) public func mp4e1() -> MP4 { .e1 }
@inline(never) public func mp4e2() -> MP4 { .e2 }
@inline(never) public func mp5e1() -> MP5 { .e1 }
@inline(never) public func mp5e2() -> MP5 { .e2 }
@inline(never) public func mp6e1() -> MP6 { .e1 }
@inline(never) public func mp6e2() -> MP6 { .e2 }
@inline(never) public func mp6a() -> MP6 { .a(true) }
@inline(never) public func mp6b() -> MP6 { .b(1) }
@inline(never) public func sp1e1() -> SP1 { .e1 }
@inline(never) public func sp1e3() -> SP1 { .e3 }
@inline(never) public func sp1pt() -> SP1 { .p(true) }
@inline(never) public func sp2e1() -> SP2 { .e1 }
@inline(never) public func sp2e2() -> SP2 { .e2 }
@inline(never) public func sp2pw() -> SP2 { .p(.w) }
@inline(never) public func sp3e1() -> SP3 { .e1 }
@inline(never) public func sp3e2() -> SP3 { .e2 }
@inline(never) public func sp4e1() -> SP4 { .e1 }
@inline(never) public func sp4e2() -> SP4 { .e2 }
@inline(never) public func sp4p1() -> SP4 { .p(1) }
@inline(never) public func sp5e1() -> SP5 { .e1 }
@inline(never) public func sp5e2() -> SP5 { .e2 }
@inline(never) public func sp6e1() -> SP6 { .e1 }
@inline(never) public func sp6e2() -> SP6 { .e2 }
@inline(never) public func vpV() -> VP { .v(()) }
@inline(never) public func vpB() -> VP { .b }
@inline(never) public func vpC() -> VP { .c }
@inline(never) public func lateE1() -> Late { .e1 }
@inline(never) public func lateE2() -> Late { .e2 }
@inline(never) public func lateP0() -> Late { .p(0) }
@inline(never) public func lateQ1() -> Late { .q(1) }

@inline(never) public func isVPv(_ x: VP) -> Bool { if case .v = x { return true }; return false }
@inline(never) public func isVPb(_ x: VP) -> Bool { x == .b }
extension VP: Equatable { public static func == (l: VP, r: VP) -> Bool { switch (l, r) { case (.a,.a),(.v,.v),(.b,.b),(.c,.c): return true; default: return false } } }
@inline(never) public func isSP4e2(_ x: SP4) -> Bool { if case .e2 = x { return true }; return false }
@inline(never) public func isSP4e1(_ x: SP4) -> Bool { if case .e1 = x { return true }; return false }
@inline(never) public func isSP4p(_ x: SP4) -> Bool { if case .p = x { return true }; return false }
@inline(never) public func isMP2e1(_ x: MP2) -> Bool { if case .e1 = x { return true }; return false }
@inline(never) public func isLateP(_ x: Late) -> Bool { if case .p = x { return true }; return false }
@inline(never) public func isLateQ(_ x: Late) -> Bool { if case .q = x { return true }; return false }
@inline(never) public func isLateE(_ x: Late) -> Bool { if case .e1 = x { return true }; if case .e2 = x { return true }; return false }
@inline(never) public func isLateE2(_ x: Late) -> Bool { if case .e2 = x { return true }; return false }
@inline(never) public func isSP1e2(_ x: SP1) -> Bool { if case .e2 = x { return true }; return false }
@inline(never) public func isSP2e2(_ x: SP2) -> Bool { if case .e2 = x { return true }; return false }
@inline(never) public func isSP3e2(_ x: SP3) -> Bool { if case .e2 = x { return true }; return false }
@inline(never) public func optDirNil(_ x: Dir?) -> Bool { x == nil }
@inline(never) public func optDirW(_ x: Dir?) -> Bool { x == .w }
@inline(never) public func optDirMake() -> Dir? { nil }
@inline(never) public func optDirS() -> Dir? { .s }
@inline(never) public func optOptDirInner() -> Dir?? { .some(nil) }
@inline(never) public func optOptDirOuter() -> Dir?? { nil }
@inline(never) public func optBoolNil() -> Bool? { nil }
@inline(never) public func optBoolIsNil(_ b: Bool?) -> Bool { b == nil }
@inline(never) public func optOptCInner() -> C?? { .some(nil) }
@inline(never) public func optOptCIsOuterNil(_ c: C??) -> Bool { c == nil }
@inline(never) public func optOptCIsInnerNil(_ c: C??) -> Bool { if case .some(.none) = c { return true }; return false }
