// Probe 3: which enum case a tag names. Field records list payload cases
// first, then the empty ones (GenReflection.cpp layoutEnum), and a C-compatible
// enum has no field descriptor and uses its raw values as tags.
import Foundation
public final class Obj { public var n = 0; public init() {} }
public struct Empty {}
public enum Color { case red, green, blue }
@objc public enum Code: Int { case low = 5, mid = 10, high = 20 }
public enum Raw: Int { case ten = 10, twenty = 20, thirty = 30 }
// Declaration order none, some, other; record order some, none, other.
public enum SP { case none; case some(Int); case other }
// Pointer payload: the empty cases are extra inhabitants (0 and 1).
public enum SPP { case first; case obj(Obj); case last }
// Every payload is empty: lowered as no-payload, tags in declaration order.
public enum EP { case a(Void); case b; case c(Empty); case d }
// Spare bits: 8 bytes.
public enum MP { case x; case a(Obj); case y; case b(Obj) }
// Extra tag byte: 17 bytes.
public enum MT { case none; case i(Int); case other; case s(String) }
// Payload is an enum byte: empty cases in Color's extra inhabitants.
public enum Nest { case x; case w(Color); case y }
public enum Outer1 { public enum Kind { case a, b, c } }
public enum Outer2 { public enum Kind { case c, b, a } }

@inline(never) public func color(_ k: Int) -> Color { k > 3 ? .blue : .green }
@inline(never) public func colorOpt(_ k: Int) -> Color? { k > 3 ? nil : .green }
@inline(never) public func colorOptOpt(_ k: Int) -> Color?? { k > 3 ? .some(nil) : nil }
@inline(never) public func code(_ k: Int) -> Code { k > 3 ? .high : .mid }
@inline(never) public func isMid(_ c: Code) -> Bool { c == .mid }
@inline(never) public func raw(_ k: Int) -> Raw { k > 3 ? .thirty : .twenty }
@inline(never) public func rawOf(_ r: Raw) -> Int { r.rawValue }
@inline(never) public func sp(_ k: Int) -> SP { k > 3 ? .other : .none }
@inline(never) public func spName(_ s: SP) -> Int { switch s { case .none: return 11; case .some(let v): return v; case .other: return 33 } }
@inline(never) public func spp(_ k: Int) -> SPP { k > 3 ? .last : .first }
@inline(never) public func ep(_ k: Int) -> EP { k > 3 ? .d : (k > 1 ? .c(Empty()) : .b) }
@inline(never) public func mp(_ k: Int) -> MP { k > 3 ? .y : .x }
@inline(never) public func mt(_ k: Int) -> MT { k > 3 ? .other : .none }
@inline(never) public func nest(_ k: Int) -> Nest { k > 3 ? .y : (k > 1 ? .w(.blue) : .x) }
@inline(never) public func kind1(_ k: Int) -> Outer1.Kind { k > 3 ? .c : .b }
@inline(never) public func kind2(_ k: Int) -> Outer2.Kind { k > 3 ? .c : .b }
@inline(never) public func isBlue(_ c: Color) -> Bool { c == .blue }
@inline(never) public func colorIndex(_ c: Color) -> Int { switch c { case .red: return 100; case .green: return 200; case .blue: return 300 } }
@inline(never) public func comparison(_ a: Int, _ b: Int) -> ComparisonResult { a < b ? .orderedAscending : (a > b ? .orderedDescending : .orderedSame) }
