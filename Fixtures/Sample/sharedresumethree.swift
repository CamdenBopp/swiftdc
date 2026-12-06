// Three async functions that end in the same code. swiftc -O keeps one
// last resume funclet (`tailA`'s) and gives the other two ONE thunk: two
// symbols at one address, `b <the kept funclet>`. That thunk has two
// owners, so it belongs to no chain.
//
// The shared tail is `return k &- v &+ 5000`, k from a context slot and v
// from x0. TRUE: `ownTail` has k = early() = 10, its await #2, and returns
// 5006. `tailA` and `tailB` have k = late() = 20, their await #1, and
// return 5016. So the kept funclet's slot is `late()`'s result on one
// way in and `early()`'s on another, and it names neither.

nonisolated(unsafe) public var srtTotal = 0
@inline(never) public func srtNote(_ x: Int) { srtTotal = srtTotal &+ x }
@inline(never) public func srtRest() async {}
@inline(never) public func srtEarly() async -> Int { 10 }
@inline(never) public func srtLate() async -> Int { 20 }
@inline(never) public func srtEcho(_ x: Int) async -> Int { x }

public func ownTail() async -> Int {
    await srtRest()
    let k = await srtEarly()
    let v = await srtEcho(4)
    return k &- v &+ 5000
}

public func tailA(_ x: Int) async -> Int {
    let k = await srtLate()
    srtNote(x)
    let v = await srtEcho(4)
    return k &- v &+ 5000
}

public func tailB(_ x: Int) async -> Int {
    let k = await srtLate()
    srtNote(x &+ 1)
    let v = await srtEcho(4)
    return k &- v &+ 5000
}
