// Probe 5: the project fixture corofinish.swift (its own source), built with -disable-callee-allocated-coro-abi

// A caller completes a `yielding mutate` access (the yield_once_2
// lowering) by calling the continuation its ramp returned, with the
// frame it gave the ramp in x0 and the allocator still in x23. There is
// no abort flag (sprint 213, O08-c):
//
//   adrp x23, …; add x23, x23, …   <- the allocator
//   mov x0, x22 ; bl Cell.value.yielding_mutate
//   …
//   mov x0, x22 ; blr x20          <- completion, on every path
//
// True behaviour: bump(_:) logs 1, adds 5, logs 2, then 3.
// bumpThrowing(_:) completes the access whether mayThrow returns or
// throws, so `log(2)` runs on both arms; only the returning arm logs 3.
public struct Fail: Error {}
@inline(never) public func log(_ n: Int) { print(n) }
@inline(never) public func mayThrow(_ n: inout Int) throws { if n > 100 { throw Fail() }; n &+= 1 }

public struct Cell {
    var n = 1
    public init() {}
    public var value: Int {
        yielding borrow { yield n }
        @inline(never) yielding mutate { log(1); yield &n; log(2) }
    }
}

@inline(never) public func bump(_ cell: inout Cell) { cell.value &+= 5; log(3) }
@inline(never) public func bumpThrowing(_ cell: inout Cell) throws { try mayThrow(&cell.value); log(3) }
