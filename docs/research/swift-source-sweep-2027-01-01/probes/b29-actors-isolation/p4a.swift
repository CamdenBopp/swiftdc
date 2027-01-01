// Probe 4a (module PA): async accessors whose names carry no `async`.
// Built with NonisolatedNonsendingByDefault, so each takes the caller's isolation first.
// Own code, written for this review.
@inline(never) public func noteA(_ i: Int) { print(i) }
public final class Table {
    public var base: Int
    public init(base: Int) { self.base = base }
    // True behaviour: returns base + i. i arrives in x2 (x0, x1 are the isolation).
    public subscript(i: Int) -> Int { get async { noteA(i); return base &+ i } }
    public var first: Int { get async { noteA(0); return base } }
    public func at(_ i: Int) async -> Int { noteA(i); return base &+ i }
}
