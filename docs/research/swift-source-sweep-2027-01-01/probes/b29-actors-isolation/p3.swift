// Probe 3: a nonisolated(nonsending) function whose first hop is to the generic
// executor, because a small @concurrent callee was inlined at its top.
// Own code, written for this review.
@inline(never) public func sink(_ a: Int, _ b: Int) { print(a, b) }
public enum E: Error { case zero }

// True behaviour: prints (a, b) on the generic executor, returns a - b.
@concurrent func cc3(_ a: Int, _ b: Int) async -> Int { sink(a, b); return a &- b }

// A method: formals a..d are in x2..x5, the caller's isolation in x0, x1, self in x20.
public struct S {
    public var k: Int
    // True behaviour: sink(b, a) then sink(d, c) after hopping back; returns (b - a) + k.
    nonisolated(nonsending) public func m(_ a: Int, _ b: Int, _ c: Int, _ d: Int) async -> Int {
        let r = await cc3(b, a)
        sink(d, c)
        return r &+ k
    }
}

// A throwing free function: same registers, no self.
nonisolated(nonsending) public func nsThrows(_ a: Int, _ b: Int, _ c: Int, _ d: Int) async throws -> Int {
    let r = await cc3(b, a)
    sink(d, c)
    if r == 0 { throw E.zero }
    return r
}

// The plain free function the existing rule covers, for contrast.
nonisolated(nonsending) public func nsPlain(_ a: Int, _ b: Int, _ c: Int, _ d: Int) async -> Int {
    let r = await cc3(b, a)
    sink(d, c)
    return r
}
