import Foundation
public final class C { public var x = 0; public init() {} }
public class D: NSObject {}
public protocol P { func f() }
public protocol CP: AnyObject { func g() }
public enum Dir { case n, e, s, w }

// Single payload whose payload has ONE extra inhabitant (null) and three empty
// cases: e1 takes the inhabitant (payload 0, tag byte 0), e2/e3 spill to the
// tag byte (GenEnum.cpp:7194 NumExtraInhabitantTagValues = min(numTags, XIs)).
public enum PX { case p(UnsafeRawPointer), e1, e2, e3 }
@inline(never) public func pxE1() -> PX { .e1 }
@inline(never) public func pxE2() -> PX { .e2 }
@inline(never) public func pxE3() -> PX { .e3 }
@inline(never) public func pxLow(_ x: PX) -> Int {      // 1 for .p and .e1 (tag byte 0), 2 for .e2/.e3
    switch x { case .p, .e1: return 1; default: return 2 }
}
@inline(never) public func pxHigh(_ x: PX) -> Bool {    // true for .e2 and .e3 (tag byte 1)
    switch x { case .e2, .e3: return true; default: return false }
}
@inline(never) public func pxIsP(_ x: PX) -> Bool { if case .p = x { return true }; return false }
@inline(never) public func pxIsE1(_ x: PX) -> Bool { if case .e1 = x { return true }; return false }
@inline(never) public func sinkInt(_ x: Int) { print(x) }
@inline(never) public func pxBranch(_ x: PX) {          // calls in the arms keep a real tag-byte branch
    switch x { case .p, .e1: sinkInt(111); default: sinkInt(222) }
}
// The same with OpaquePointer.
public enum OX { case p(OpaquePointer), e1, e2 }
@inline(never) public func oxBranch(_ x: OX) { switch x { case .p, .e1: sinkInt(111); default: sinkInt(222) } }
@inline(never) public func oxE1() -> OX { .e1 }
@inline(never) public func oxE2() -> OX { .e2 }

// ObjC-refcounted class references have fewer spare bits than native ones.
public enum MO1 { case a(NSObject), b(NSObject), e1, e2 }
public enum MO2 { case a(D), b(C), e1, e2 }
@inline(never) public func mo1e1() -> MO1 { .e1 }
@inline(never) public func mo1e2() -> MO1 { .e2 }
@inline(never) public func mo2e1() -> MO2 { .e1 }
@inline(never) public func mo2e2() -> MO2 { .e2 }
// Existentials and functions as single payloads.
public enum XE { case e(Error), none, other }
public enum XA { case a(Any), none, other }
public enum XP { case p(any P), none, other }
public enum XC { case c(any CP), none, other }
public enum XF { case f(() -> Void), none, other }
public enum XM { case m(Any.Type), none, other }
@inline(never) public func xeOther() -> XE { .other }
@inline(never) public func xaOther() -> XA { .other }
@inline(never) public func xpOther() -> XP { .other }
@inline(never) public func xcOther() -> XC { .other }
@inline(never) public func xfOther() -> XF { .other }
@inline(never) public func xmOther() -> XM { .other }
@inline(never) public func xeNone() -> XE { .none }
// Nested extra inhabitants.
public enum In { case p(C), x, y }
public enum Out { case i(In), o1, o2 }
public enum BoolOpt { case p(Bool?), b1, b2 }
public enum DD { case p(Dir?), d1 }
@inline(never) public func outO1() -> Out { .o1 }
@inline(never) public func outO2() -> Out { .o2 }
@inline(never) public func outIX() -> Out { .i(.x) }
@inline(never) public func boB2() -> BoolOpt { .b2 }
@inline(never) public func ddD1() -> DD { .d1 }
// Multi-payload where one payload is a no-payload enum and one a Bool.
public enum MB { case a(Dir), b(Bool), e1, e2 }
@inline(never) public func mbE2() -> MB { .e2 }
// Multi-payload mixing String and class.
public enum MS { case s(String), c(C), e1, e2 }
@inline(never) public func msE1() -> MS { .e1 }
@inline(never) public func msE2() -> MS { .e2 }
// Float payloads.
public enum FD { case d(Double), none, other }
@inline(never) public func fdOther() -> FD { .other }
@inline(never) public func fdBranch(_ x: FD) { switch x { case .d: sinkInt(1); default: sinkInt(2) } }
@inline(never) public func fdAfter(_ x: FD, _ k: Int) { sinkInt(k) }
