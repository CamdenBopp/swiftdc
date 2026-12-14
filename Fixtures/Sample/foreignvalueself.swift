// A caller keeps an address in callee-saved x20 across a call to another
// module's struct member. That member takes `self` as its one word after the
// formal (`mov x0, #3; mov x1, <n>; bl Reading.scaled`), so x20 is the
// caller's own address and no receiver.
//
// True behaviour:
// - tally(&t, &c, r) adds r.scaled(3) = r.n * 3 to t and 1 to c. Both
//   `inout` addresses outlive the call, in x19 and x20.
// - tallyDoubled(&t, &c, r) adds r.doubled = r.n * 2 to t and 1 to c.
// - foreign_value_self_parked_address(n) (foreignvalueself.s) returns
//   Reading(n: n).scaled(3) = n * 3 through a frame slot whose address it
//   keeps in x20 across the call.
// - advance(&r) calls the mutating r.bump(3): `self` is r's address, in x20.
//   The import cannot tell this from the calls above, so its receiver is
//   declined too.
// - viaClass(g) is g.scaled(3) with the reference g in x20.
// - bridge(u) is u._bridgeToObjectiveC(): URL is a resilient struct of a
//   system library, so `self` is u's address in x20.
// - advanceLocal(&l) calls this image's own mutating Local.bump(3), whose
//   body reads and writes through x20.
import Foundation
import ForeignValueSelfKit

@inline(never) public func tally(_ total: inout Int, _ count: inout Int, _ r: Reading) {
    total &+= r.scaled(3)
    count &+= 1
}

@inline(never) public func tallyDoubled(_ total: inout Int, _ count: inout Int, _ r: Reading) {
    total &+= r.doubled
    count &+= 1
}

@inline(never) public func advance(_ r: inout Reading) { r.bump(3) }

@inline(never) public func viaClass(_ g: Gauge) -> Int { g.scaled(3) }

@inline(never) public func bridge(_ u: URL) -> NSURL { u._bridgeToObjectiveC() }

public struct Local {
    public var n: Int
    public init(n: Int) { self.n = n }
    @inline(never) public mutating func bump(_ k: Int) { n &+= k }
}

@inline(never) public func advanceLocal(_ l: inout Local) { l.bump(3) }

// Reading is one word, so in each of these `self` is that word in a
// register and x20 is the caller's own `inout` address.
// - tallyMade(&t, &c, n): Reading.make(n) returns the Reading in x0, where
//   doubled takes it as `self`. Adds (n + 1) * 2 to t and 1 to c.
// - tallyNoted(&t, &c, r): kitNote() returns nothing, then r is moved into
//   x1 for scaled(3). Adds r.n * 3 to t and 1 to c.
@inline(never) public func tallyMade(_ total: inout Int, _ count: inout Int, _ n: Int) {
    total &+= Reading.make(n).doubled
    count &+= 1
}

@inline(never) public func tallyNoted(_ total: inout Int, _ count: inout Int, _ r: Reading) {
    kitNote()
    total &+= r.scaled(3)
    count &+= 1
}

// Wide is five words, so its `self` is its address in x20 in each of these.
// - wideMade(n) builds one through a result address and totals it, then
//   reads its last field through the same address: 5n + 10, plus n + 4.
// - wideNoted(&w) calls kitNote(), which returns nothing, then w.total(),
//   then reads w.e through the address it kept: the total plus w.e.
@inline(never) public func wideMade(_ n: Int) -> Int {
    let w = Wide.make(n)
    return w.total() &+ w.e
}

@inline(never) public func wideNoted(_ w: inout Wide) -> Int {
    kitNote()
    let t = w.total()
    return t &+ w.e
}

@_silgen_name("foreign_value_self_parked_address")
public func parkedAddress(_ n: Int) -> Int

@_silgen_name("foreign_value_self_made_then_parked")
public func madeThenParked(_ n: Int) -> Int

@_silgen_name("foreign_value_self_noted_then_parked")
public func notedThenParked(_ n: Int) -> Int

@_silgen_name("foreign_value_self_scratch_then_parked")
public func scratchThenParked(_ n: Int) -> Int

@_silgen_name("foreign_value_self_bumped_then_scaled")
public func bumpedThenScaled(_ n: Int) -> Int

// What the machine does with each body above: 1 when every result is the
// true one.
@_cdecl("foreign_value_self_oracle")
public func foreignValueSelfOracle() -> Int64 {
    var total = 100, count = 0
    tally(&total, &count, Reading(n: 7))
    guard total == 121, count == 1 else { return 0 }
    tallyDoubled(&total, &count, Reading(n: 7))
    guard total == 135, count == 2 else { return 0 }
    guard parkedAddress(7) == 21 else { return 0 }
    guard madeThenParked(7) == 16, notedThenParked(7) == 21, scratchThenParked(7) == 16 else { return 0 }
    guard bumpedThenScaled(7) == 30 else { return 0 }
    var reading = Reading(n: 7)
    advance(&reading)
    guard reading.n == 10 else { return 0 }
    guard viaClass(Gauge(n: 7)) == 21 else { return 0 }
    guard bridge(URL(fileURLWithPath: "/example/leaf")).lastPathComponent == "leaf" else { return 0 }
    var made = 0, noted = 0, calls = 0
    tallyMade(&made, &calls, 7)
    tallyNoted(&noted, &calls, Reading(n: 7))
    guard made == 16, noted == 21, calls == 2 else { return 0 }
    guard wideMade(1) == 20 else { return 0 }
    var wide = Wide.make(1)
    guard wideNoted(&wide) == 20 else { return 0 }
    var local = Local(n: 7)
    advanceLocal(&local)
    return local.n == 10 ? 1 : 0
}
