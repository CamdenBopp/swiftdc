// Two async functions that end in the same code. At -O swiftc keeps one
// last resume funclet, `tailOfFirst`'s, and makes the other a thunk that
// branches into it (`b <tailOfFirst…TQ2_>`), so the kept funclet runs in
// either function's context.
//
// The shared funclet is `return k &+ v &+ 5000`: k from a context slot
// and v from x0. True: in tailOfFirst k is early() and v its third
// await's result. In tailOfSecond k is late(), which it awaits first: it
// never calls early(), and the slot the funclet reads holds late()'s
// result there.

nonisolated(unsafe) public var sharedResumeTotal = 0

@inline(never) public func note(_ x: Int) { sharedResumeTotal = sharedResumeTotal &+ x }
@inline(never) public func rest() async {}
@inline(never) public func early() async -> Int { 10 }
@inline(never) public func late() async -> Int { 20 }
@inline(never) public func echo(_ x: Int) async -> Int { x }

public func tailOfFirst() async -> Int {
    await rest()
    let k = await early()
    let v = await echo(4)
    return k &+ v &+ 5000
}

public func tailOfSecond(_ x: Int) async -> Int {
    let k = await late()
    note(x)
    let v = await echo(4)
    return k &+ v &+ 5000
}

// Alone in its shape: its last funclet is its own and keeps its names.
public func tailAlone() async -> Int {
    let k = await early()
    let v = await echo(6)
    return k &+ v &+ 7000
}
