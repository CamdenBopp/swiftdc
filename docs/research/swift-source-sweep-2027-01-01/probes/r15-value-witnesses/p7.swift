// Probe 7: a word test of a doubleword call result. True behaviour of lowZero: 1 iff the LOW 32 bits
// of wide() are zero (so 1 for 0x1_0000_0000), else 2.
public var seed = 0x1_0000_0000
@inline(never) public func wide() -> Int { seed }
@inline(never) public func note(_ x: Int) {}
@inline(never) public func lowZero() -> Int {
    let v = wide()
    if Int32(truncatingIfNeeded: v) == 0 { note(1); return 1 }
    note(2); return 2
}
@inline(never) public func lowZeroKeep() -> Int {
    let v = wide()
    if Int32(truncatingIfNeeded: v) == 0 { note(v); return 1 }
    note(v &+ 1); return 2
}
