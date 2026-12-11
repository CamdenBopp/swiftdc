// A caller completes a legacy `_modify` access by calling the
// continuation the ramp returned in x0, with the frame buffer it gave
// the ramp in x0 and the abort flag in x1 (sprints 211 and 212, O08-a
// and O08-b):
//
//   add x0, sp, #0x18 ; bl  Cell.value.modify   <- x0 out: continuation
//   …                                            the access
//   add x0, sp, #0x18 ; mov w1, #0 ; blr x8     <- normal completion
//
// True behaviour: bump(_:) logs 1, adds 5, logs 2, then 3; its one
// resume has abort false. bumpThrowing(_:) resumes with abort false
// when mayThrow returns and abort true when it throws; a legacy
// coroutine still runs `log(2)` either way. bumpTwo(_:_:) holds two
// accesses at once and ends them innermost first, each with its own
// buffer.
public struct Fail: Error {}
@inline(never) public func log(_ n: Int) { print(n) }
@inline(never) public func mayThrow(_ n: inout Int) throws { if n > 100 { throw Fail() }; n &+= 1 }

public struct Cell {
    var n = 1
    var m = 2
    public init() {}
    public var value: Int {
        get { n }
        @inline(never) _modify { log(1); yield &n; log(2) }
    }
    public var other: Int {
        get { m }
        @inline(never) _modify { yield &m }
    }
}

@inline(never) public func bump(_ cell: inout Cell) { cell.value &+= 5; log(3) }
@inline(never) public func bumpThrowing(_ cell: inout Cell) throws { try mayThrow(&cell.value); log(3) }
@inline(never) public func bumpTwo(_ a: inout Cell, _ b: inout Cell) { swap(&a.value, &b.other) }
