// enumstore.swift (sweep s08-1): stores and compares of enum fields. A no-payload enum value is its case's TAG
// (the declaration index), not its raw value.
//   Dir:   north tag 0 raw 1, east tag 1 raw 2, south tag 2 raw 3, west tag 3 raw 4
//   Level: low 0, mid 1, high 2, top 3 (Comparable, no raw value)
//   Odd:   five tag 0 raw 5, one tag 1 raw 1, nine tag 2 raw 9, two tag 3 raw 2
// A printed `2` beside a Dir reads as raw 2, `.east`; the true case is `.south`.
//
public enum Dir: Int { case north = 1, east, south, west }
public enum Level: Comparable { case low, mid, high, top }
public enum Odd: Int { case five = 5, one = 1, nine = 9, two = 2 }

public final class Ship {
    public var dir: Dir = .north          // +0x10, 1 byte
    public var maybe: Dir? = nil          // +0x11, Optional<Dir>: nil is 4
    public var byte: UInt8 = 0            // +0x12
    public var level: Level = .low        // +0x13
    public var odd: Odd = .five           // +0x14
    public var count: Int = 0             // +0x18
    public init() {}

    // ---- (a) a tag constant stored to an enum-typed field ----
    // `mov w8,#2; strb w8,[x20,#0x10]`. TRUE: self.dir = .south
    @inline(never) public func turnSouth() { dir = .south }
    // TRUE: self.count = 2; self.dir = .west (tag 3). The Int keeps its 2.
    @inline(never) public func setBoth() { count = 2; dir = .west }
    // TRUE: self.level = .high (tag 2)
    @inline(never) public func raise() { level = .high }
    // `csel`/`cinc` of tags 1 and 3. TRUE: self.dir = f ? .east : .west
    @inline(never) public func choose(_ f: Bool) { dir = f ? .east : .west }
    // controls that must stay numbers:
    // Optional<Dir> is not the enum: .some(.south) is 2, nil is 4.
    @inline(never) public func setMaybeSouth() { maybe = .south }
    @inline(never) public func setMaybeNil() { maybe = nil }
    // a UInt8 field. TRUE: self.byte = 2
    @inline(never) public func setByteTwo() { byte = 2 }

    // ---- (b) an enum-typed field compared with a tag constant ----
    // `ldrb w8,[x20,#0x10]; cmp w8,#2; cset eq`. TRUE: self.dir == .south
    @inline(never) public func isSouth() -> Bool { dir == .south }
    // TRUE: self.dir == .west ? count + 1 : count * 3
    @inline(never) public func pickBy() -> Int { if dir == .west { return count &+ 1 }; return count &* 3 }
    // -O: `cmp w8,#3; cset lo`. TRUE: self.level < .top (tags 0...2)
    @inline(never) public func belowTop() -> Bool { level < .top }
    // -O: `cmp w8,#2; cset lo`. TRUE: odd is .five or .one (tags 0, 1). In raw
    // values that is {5, 1}: no ordering of raw values says it.
    @inline(never) public func firstTwo() -> Bool { switch odd { case .five, .one: return true; default: return false } }
    // controls: TRUE self.byte == 2; Optional compare stays a number.
    @inline(never) public func byteIsTwo() -> Bool { byte == 2 }
    @inline(never) public func maybeIsSouth() -> Bool { maybe == .south }
}

// Four enum fields in a row, all set to their first case: at -O one 32-bit
// store of zero covers the four. TRUE: a = b = c = d = .north. A store that
// spans several fields names no one case.
public final class Quad {
    public var a: Dir = .north
    public var b: Dir = .north
    public var c: Dir = .north
    public var d: Dir = .north
    public var tail: Int = 0
    public init() {}
    @inline(never) public func reset() { a = .north; b = .north; c = .north; d = .north }
}

public struct Boat {
    public var n: Int
    public var dir: Dir
    // (a) store through x20 as an address. TRUE: self.dir = .east (tag 1)
    @inline(never) public mutating func turnEast() { dir = .east }
    // (b) self by value, dir in x1. TRUE: self.dir == .east
    @inline(never) public func isEast() -> Bool { dir == .east }
}

// (a) through a class argument. TRUE: s.dir = .south
@inline(never) public func argShipSet(_ s: Ship) { s.dir = .south }
// (a) TRUE: s.dir = b ? .east : .west
@inline(never) public func argShipChoose(_ s: Ship, _ b: Bool) { s.dir = b ? .east : .west }
// controls through a class argument. TRUE: s.maybe = .south (Optional<Dir>,
// whose .some(.south) is 2 and nil 4), s.byte = 2, s.count = 2: numbers.
@inline(never) public func argShipControls(_ s: Ship) { s.maybe = .south; s.byte = 2; s.count = 2 }
// (b) TRUE: s.dir == .south ; b.dir == .west (tag 3)
@inline(never) public func argShipIs(_ s: Ship) -> Bool { s.dir == .south }
@inline(never) public func argBoatIs(_ b: Boat) -> Bool { b.dir == .west }

nonisolated(unsafe) public var current: Dir = .north
nonisolated(unsafe) public var plain: Int = 0
// (a) a global of enum type. TRUE: current = .south (tag 2)
@inline(never) public func setGlobalSouth() { current = .south }
// control. TRUE: plain = 2
@inline(never) public func setPlainTwo() { plain = 2 }

// ---- (b) an enum formal compared with a tag constant ----
// already named at HEAD: `cmp w0,#2; cset eq`. TRUE: d == .south
@inline(never) public func isSouth(_ d: Dir) -> Bool { d == .south }
@inline(never) public func notWest(_ d: Dir) -> Bool { d != .west }
// -O: `cmp w0,#3; cset lo`. TRUE: l <= .high, the same as l < .top
@inline(never) public func atMostHigh(_ l: Level) -> Bool { l <= .high }
// -O: `cmp w0,#1; cset hi`. TRUE: l >= .high, the same as l > .mid
@inline(never) public func atLeastHigh(_ l: Level) -> Bool { l >= .high }
// control: Int beside the enum. TRUE: k == 2 && d == .east
@inline(never) public func mixed(_ k: Int, _ d: Dir) -> Bool { k == 2 && d == .east }
// tag arithmetic no case names. -O: `sub w8,w0,#1; cmp w8,#2; cset lo`.
// TRUE: d is .east or .south
@inline(never) public func twoOf(_ d: Dir) -> Int { switch d { case .east, .south: return 7; default: return 9 } }

// ---- (b) an ordered compare of tags is a set of cases ----
// Ten cases. -O: `cmp w0,#5; cset lo`. TRUE: w is one of w0...w4; five
// cases either way, too many to list, so the tag stays a number.
public enum Wide { case w0, w1, w2, w3, w4, w5, w6, w7, w8, w9 }
@inline(never) public func lowHalf(_ w: Wide) -> Bool {
    switch w { case .w0, .w1, .w2, .w3, .w4: return true; default: return false }
}
// TRUE: w is w8 or w9 (tags above 7).
@inline(never) public func topTwo(_ w: Wide) -> Bool {
    switch w { case .w8, .w9: return true; default: return false }
}
// the negation: `cmp w8, #8; cset ne` over the masked tag. TRUE: w is
// neither .w8 nor .w9
@inline(never) public func notTopTwo(_ w: Wide) -> Bool {
    switch w { case .w8, .w9: return false; default: return true }
}
// four cases one mask apart: `and w8, w0, #0xfc; cmp w8, #4` if it
// lowers to a mask. TRUE: w is .w4, .w5, .w6 or .w7
@inline(never) public func midFour(_ w: Wide) -> Bool {
    switch w { case .w4, .w5, .w6, .w7: return true; default: return false }
}
// control: the same masked compare of a UInt8, not an enum. TRUE:
// (b & 0xf0) == 0x30, a number
@inline(never) public func byteTopTwo(_ b: UInt8) -> Bool { b & 0xf0 == 0x30 }
// control: a UInt8 field, not an enum. TRUE: s.byte < 3
@inline(never) public func byteBelowThree(_ s: Ship) -> Bool { s.byte < 3 }
