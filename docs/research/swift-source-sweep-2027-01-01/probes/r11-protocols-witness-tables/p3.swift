// Probe 3: argument lists of witness calls named by shape (no method descriptor).
public struct Big { var a: Int, b: Int, c: Int, d: Int, e: Int }
public protocol S {
    subscript(d: Double) -> Int { get }            // requirement 0: getter, takes d0
    subscript(i: Int, j: Int) -> Int { get set }   // 1 getter, 2 setter, 3 modify
    static func sd(_ d: Double) -> Int             // 4: static method, d0
    static func si(_ a: Int, _ b: Int) -> Int      // 5
    init(d: Double)                                // 6: init, d0
    init(a: Int, b: Int)                           // 7
    func md(_ d: Double) -> Int                    // 8
    func mi(_ a: Int, _ b: Int) -> Int             // 9
    func mbig(_ b: Big) -> Int                     // 10: indirect formal
    static var sv: Double { get set }              // 11 getter 12 setter 13 modify
    func mself() -> Self                           // 14: indirect result
    func mthrows(_ a: Int) throws -> Int           // 15
    var fv: Double { get set }                     // 16 getter, 17 setter (d0), 18 modify
}
@inline(never) public func gSubD<T: S>(_ t: T, _ d: Double) -> Int { t[d] }
@inline(never) public func gSubII<T: S>(_ t: T, _ i: Int, _ j: Int) -> Int { t[i, j] }
@inline(never) public func gSD<T: S>(_ t: T.Type, _ d: Double) -> Int { T.sd(d) }
@inline(never) public func gSI<T: S>(_ t: T.Type, _ a: Int, _ b: Int) -> Int { T.si(a, b) }
@inline(never) public func gInitD<T: S>(_ d: Double) -> T { T(d: d) }
@inline(never) public func gInitII<T: S>(_ a: Int, _ b: Int) -> T { T(a: a, b: b) }
@inline(never) public func gMD<T: S>(_ t: T, _ d: Double) -> Int { t.md(d) }
@inline(never) public func gMI<T: S>(_ t: T, _ a: Int, _ b: Int) -> Int { t.mi(a, b) }
@inline(never) public func gBig<T: S>(_ t: T, _ b: Big) -> Int { t.mbig(b) }
@inline(never) public func gSVSet<T: S>(_ t: T.Type, _ d: Double) { T.sv = d }
@inline(never) public func gFVSet<T: S>(_ t: inout T, _ d: Double) { t.fv = d }
@inline(never) public func gSelf<T: S>(_ t: T) -> T { t.mself() }
@inline(never) public func gThrows<T: S>(_ t: T, _ a: Int) throws -> Int { try t.mthrows(a) }

@inline(never) public func eSubD(_ e: any S, _ d: Double) -> Int { e[d] }
@inline(never) public func eSubII(_ e: any S, _ i: Int, _ j: Int) -> Int { e[i, j] }
@inline(never) public func eMD(_ e: any S, _ d: Double) -> Int { e.md(d) }
@inline(never) public func eMI(_ e: any S, _ a: Int, _ b: Int) -> Int { e.mi(a, b) }
@inline(never) public func eBig(_ e: any S, _ b: Big) -> Int { e.mbig(b) }
@inline(never) public func eFV(_ e: any S) -> Double { e.fv }

public protocol SC: AnyObject {
    subscript(d: Double) -> Int { get }
    func md(_ d: Double) -> Int
    func mi(_ a: Int, _ b: Int) -> Int
    var fv: Double { get set }
}
@inline(never) public func cSubD(_ e: any SC, _ d: Double) -> Int { e[d] }
@inline(never) public func cMD(_ e: any SC, _ d: Double) -> Int { e.md(d) }
@inline(never) public func cMI(_ e: any SC, _ a: Int, _ b: Int) -> Int { e.mi(a, b) }
@inline(never) public func cFVSet(_ e: any SC, _ d: Double) { e.fv = d }
