// Probe 4: the generic specialization of an existential-to-generic clone, and subscript getters.
public protocol Shape { func area(_ k: Int) -> Int; subscript(f: Double) -> Int { get }; subscript(s: String) -> Int { get }; subscript(i: Int) -> Int { get } }
public protocol Obj: AnyObject { func poke(_ k: Int) -> Int; subscript(f: Double) -> Int { get }; subscript(i: Int) -> Int { get } }
public final class Ob: Obj { public var w: Int = 3; public init() {}; public func poke(_ k: Int) -> Int { w &+ k }; public subscript(f: Double) -> Int { Int(f) }; public subscript(i: Int) -> Int { i } }
public struct Pt: Shape { var a: Int, b: Int; public func area(_ k: Int) -> Int { a &* k &+ b }; public subscript(f: Double) -> Int { Int(f) }; public subscript(s: String) -> Int { s.count }; public subscript(i: Int) -> Int { i &+ a } }

@inline(never) public func takeClass3(_ o: any Obj, _ k: Int, _ j: Int) -> Int { o.poke(1) &+ j }
@inline(never) public func callClass3(_ o: Ob, _ k: Int) -> Int { takeClass3(o, k, 7) }
@inline(never) public func takeOpaque3(_ s: any Shape, _ k: Int, _ j: Int) -> Int { s.area(1) &+ j }
@inline(never) public func callOpaque3(_ k: Int) -> Int { takeOpaque3(Pt(a: k, b: 2), k, 7) }
@inline(never) public func takeLate(_ k: Int, _ o: any Obj, _ j: Int) -> Int { o.poke(k) &- j }
@inline(never) public func callLate(_ o: Ob, _ k: Int) -> Int { takeLate(k, o, 9) }

@inline(never) public func subD(_ o: any Obj, _ f: Double) -> Int { o[f] }
@inline(never) public func subI(_ o: any Obj, _ i: Int) -> Int { o[i] }
@inline(never) public func subGD<T: Shape>(_ t: T, _ f: Double) -> Int { t[f] }
@inline(never) public func subGS<T: Shape>(_ t: T, _ s: String) -> Int { t[s] }
@inline(never) public func subGI<T: Shape>(_ t: T, _ i: Int) -> Int { t[i] }
@inline(never) public func subOD(_ s: any Shape, _ f: Double) -> Int { s[f] }
@inline(never) public func subOS(_ s: any Shape, _ t: String) -> Int { s[t] }
