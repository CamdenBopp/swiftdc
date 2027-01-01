// Probe 2: what a ramp yields, and what callers do with it.
@inline(never) func sink(_ x: Int) {}
@inline(never) func mayThrow(_ x: Int) throws -> Int { if x == 42 { throw E.bad }; return x &+ 1 }
enum E: Error { case bad }

public class Holder {                 // non-final: accessors go through the vtable
    var count: Int = 1
    var other: Int = 2
    var a: Int = 3
    var c: Int = 4
    var log: Int = 0

    // yields the OLD count: loaded before the store. Truth: yield old (count before += 1)
    public var stale: Int {
        _read { let old = count; count = old &+ 7; yield old }
    }
    // yields (old a, c) after a is overwritten
    public var stalePair: (Int, Int) {
        _read { let old = a; a = c; let t = (old, c); yield t }
    }
    // post-yield work is skipped when the caller aborts
    public var tracked: Int {
        get { count }
        _modify { yield &count; log &+= 1 }
    }
    public var plain: Int {
        _read { yield other }
        _modify { yield &other }
    }
    public subscript(i: Int, j: Int) -> Int {
        _read { yield i == 0 ? a : c &+ j }
        _modify { if i == 0 { yield &a } else { c &+= j; yield &c } }
    }
    public init() {}
}

public protocol Countable { var plain: Int { get set } }
extension Holder: Countable {}

public struct Grid {
    var cells: [Int]
    var w: Int
    public subscript(r: Int, c: Int) -> Int {
        _read { yield cells[r &* w &+ c] }
        _modify { yield &cells[r &* w &+ c] }
    }
}

// callers
public func peek(_ h: Holder) -> Int { h.plain &+ 100 }
public func peekStale(_ h: Holder) -> Int { h.stale &* 3 }
public func bump(_ h: Holder) { h.tracked &+= 5 }
public func bumpThrowing(_ h: Holder) throws { h.tracked = try mayThrow(h.tracked) }
public func bumpInScope(_ h: Holder) throws { try withUnsafeMutablePointer(to: &h.tracked) { p in p.pointee = try mayThrow(p.pointee) } }
public func bumpExistential(_ p: inout any Countable) { p.plain &+= 9 }
public func bumpGeneric<T: Countable>(_ p: inout T) { p.plain &+= 11 }
public func bumpSub(_ h: Holder, _ i: Int) { h[i, 2] &+= 13 }
public func bumpGrid(_ g: inout Grid, _ r: Int) { g[r, 1] &+= 17 }
public func nested(_ h: Holder, _ k: Holder) { swap(&h.tracked, &k.plain) }
