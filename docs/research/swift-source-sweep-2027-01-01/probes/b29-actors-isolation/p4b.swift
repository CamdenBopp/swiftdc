// Probe 4b (module PB): callers of PA's async accessors from another image.
import PA
public actor Reader {
    var seen = 0
    public init() {}
    // True behaviour: t[i + 1] + seen; the call passes (self, witness table, i + 1), t in x20.
    public func read(_ t: Table, _ i: Int) async -> Int { await t[i &+ 1] &+ seen }
    public func call(_ t: Table, _ i: Int) async -> Int { await t.at(i &+ 1) &+ seen }
}
// True behaviour: t[5] + i; the call passes (nil, nil, 5).
@concurrent public func readFree(_ t: Table, _ i: Int) async -> Int { await t[5] &+ i }
@concurrent public func callFree(_ t: Table, _ i: Int) async -> Int { await t.at(5) &+ i }
