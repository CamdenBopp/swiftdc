// An await of another image's async subscript getter. The getter is
// nonisolated(nonsending) there, so the call passes the caller's isolation
// first: `mov x0, #0; mov x1, #0; mov w2, #5; b <stub>` from a function
// with no isolation, the receiver in x20. The getter's name has no
// `async` in it and its body is not in this image, so nothing here says
// whether x0 or x2 is the index. The index is x2.
import AwaitedGetterProvider

// True behaviour: t[5] + i. The call passes (nil, nil, 5).
@concurrent public func readFive(_ t: Table, _ i: Int) async -> Int { await t[5] &+ i }

// True behaviour: t[0] + i. The call passes (nil, nil, 0): x0 and x2 hold
// the same value, so the index is 0 wherever the formals start.
@concurrent public func readZero(_ t: Table, _ i: Int) async -> Int { await t[0] &+ i }

// True behaviour: t.first + i. The call passes (nil, nil) and no formal.
@concurrent public func readFirst(_ t: Table, _ i: Int) async -> Int { await t.first &+ i }

// The method's name says `async`. True behaviour: t.at(5) + i.
@concurrent public func callFive(_ t: Table, _ i: Int) async -> Int { await t.at(5) &+ i }

// From an actor the isolation is the actor and its witness table.
// True behaviour: t[i + 1] + seen.
public actor Reader {
    var seen = 0
    public init() {}
    public func read(_ t: Table, _ i: Int) async -> Int { await t[i &+ 1] &+ seen }
}

// A value receiver: the call passes (nil, nil, i, 4).
// True behaviour: Pair(a: i, b: 4).total, which is i + 4.
@concurrent public func readTotal(_ i: Int) async -> Int { await Pair(a: i, b: 4).total }
