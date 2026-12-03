// An async function with no isolation hops to the generic executor on
// entry, and its parameters start at x0.
//
// Bank.plain: `nonisolated func plain(_ x: Int) async -> Int { x + 1 }`.
// The entry stores x to the frame and hops; the resume funclet loads it
// and returns x + 1. Nothing else touches the frame.
public actor Bank {
    public nonisolated func plain(_ x: Int) async -> Int { x + 1 }
}
