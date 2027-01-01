// Probe 2: IRGen's outlined helpers for fixed-layout types.
public final class Ref { public var n = 0; public init() {} }

// Loadable multi-payload enum with refcounted payloads: "outlined copy of" / "outlined consume of"
// take the exploded payload words and the tag, and return nothing.
public enum Tok { case name(String), ref(Ref), pair(Ref, Ref), none }

// A loadable enum whose parameter schema has more than 15 elements: its tag store, tag read and
// payload projection are outlined (GenEnum.cpp shouldOutlineEnumValueOperation).
public struct Wide { public var a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q: Int }
public struct Wide2 { public var a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q, r: UInt }
public enum BigE { case one(Wide), two(Wide2), empty }

// Large loadable struct of references: "outlined retain of" / "outlined release of" take its address.
public struct Refs { public var a, b, c, d, e, f: Ref; public var s, t: String }

public var gTok: Tok = .none
public var gBig: BigE = .empty
public var gRefs: Refs? = nil

@inline(never) public func sinkTok(_ t: Tok) {}
@inline(never) public func sinkInt(_ x: Int) {}
@inline(never) public func keepTok(_ t: Tok) { gTok = t }                // outlined copy of Tok + outlined consume of old
@inline(never) public func twoToks(_ t: Tok) { sinkTok(t); gTok = t }
@inline(never) public func bigKind(_ e: inout BigE) -> Int {            // outlined enum get tag (if emitted)
    switch e { case .one: return 1; case .two: return 2; case .empty: return 3 }
}
@inline(never) public func bigFirst(_ e: inout BigE) -> Int {           // outlined enum project data for load
    switch e { case .one(let w): return w.q; case .two(let w): return Int(w.r); case .empty: return -1 }
}
@inline(never) public func bigSet(_ e: inout BigE, _ w: Wide) { e = .one(w) }   // outlined enum tag store
@inline(never) public func bigSet2(_ e: inout BigE, _ w: Wide2) { e = .two(w) }
@inline(never) public func bigClear(_ e: inout BigE) { e = .empty }
@inline(never) public func keepRefs(_ r: Refs) { gRefs = r }
@inline(never) public func copyRefs(_ r: inout Refs) -> Refs { r }
@inline(never) public func setRefs(_ d: inout Refs, _ s: Refs) { d = s }
@inline(never) public func firstN(_ r: Refs) -> Int { r.a.n }
