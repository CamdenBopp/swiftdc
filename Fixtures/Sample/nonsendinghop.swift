// A nonisolated(nonsending) function whose first hop is to the generic
// executor. Optimized, the @concurrent `swapped` is inlined at the top of
// each caller, its own prolog hop (to the generic executor) comes first and
// the caller's hop to its isolation is gone: `stp x0, x1, [x22, #0x10];
// mov x1, #0; mov x2, #0; b swift_task_switch`. The caller's isolation is
// still x0 and x1 and its formals still start at x2: it saves both words
// and hops back to them (`bl _swift_implicitisolationactor_to_executor_cast`)
// before it returns. So a generic hop at entry does not prove there is no
// isolation prefix. -Onone inlines nothing and has no such hop.
@inline(never) public func sink(_ a: Int, _ b: Int) { print(a, b) }
public enum Zero: Error { case zero }

// True behaviour: sink(a, b) on the generic executor; returns a - b.
@concurrent func swapped(_ a: Int, _ b: Int) async -> Int { sink(a, b); return a &- b }

// x0, x1 = the caller's isolation; x2...x5 = a...d.
// True behaviour: sink(b, a), hop back, sink(d, c); returns b - a.
nonisolated(nonsending) public func plain(_ a: Int, _ b: Int, _ c: Int, _ d: Int) async -> Int {
    let r = await swapped(b, a)
    sink(d, c)
    return r
}

// The same, throwing: the body-reads proof of the prefix does not cover it.
// True behaviour: sink(b, a), hop back, sink(d, c); throws when b == a,
// else returns b - a.
nonisolated(nonsending) public func throwing(_ a: Int, _ b: Int, _ c: Int, _ d: Int) async throws -> Int {
    let r = await swapped(b, a)
    sink(d, c)
    if r == 0 { throw Zero.zero }
    return r
}

// c and d are unused, so the entry reads x0 to x3 only: exactly the
// registers four formals without a prefix would use.
// True behaviour: sink(b, a), hop back; returns b - a.
nonisolated(nonsending) public func headOnly(_ a: Int, _ b: Int, _ c: Int, _ d: Int) async -> Int {
    await swapped(b, a)
}

// A method: self in x20, the isolation in x0 and x1, a...d in x2...x5.
// True behaviour: sink(b, a), hop back, sink(d, c); returns (b - a) + k.
public struct Box {
    public var k: Int
    nonisolated(nonsending) public func method(_ a: Int, _ b: Int, _ c: Int, _ d: Int) async -> Int {
        let r = await swapped(b, a)
        sink(d, c)
        return r &+ k
    }
}

// No isolation: x0 = a, and x1 is never read. The hop is the function's
// own, and the proof stands. True behaviour: sink(a, a); returns a + 1.
@concurrent public func one(_ a: Int) async -> Int { sink(a, a); return a &+ 1 }

// No isolation: x0 = a, x1 = b, both saved before the hop. A nonsending
// function that read no formal before its hop would save x0 and x1 the
// same way, so the entry alone does not say which this is.
// True behaviour: sink(b, a); returns a - b.
@concurrent public func two(_ a: Int, _ b: Int) async -> Int { sink(b, a); return a &- b }
