// A Swift closure stored as a block-convertible escaping value gets a
// reabstraction thunk and a partial-apply forwarder for it. The forwarder
// loads the closure's function and context into x1 and x2 and branches to
// the thunk, which passes x0 and d0 on through `blr x1`. True behaviour:
// the thunk takes (Int in x0, Double in d0, function x1, context x2); its
// body proves only x0 to x2, so a call lists those and ends in `…`.
public final class Holder {
    public var f: ((Int, Double) -> Double)?
    public init() {}
}
@inline(never) public func store(_ h: Holder, _ g: @escaping (Int, Double) -> Double) {
    h.f = g
}
@inline(never) public func callBlock(_ b: @convention(block) (Int, Double) -> Double) -> Double { b(7, 2.5) }
@inline(never) public func useIt(_ k: Double) -> Double { callBlock { n, x in Double(n) + x + k } }
