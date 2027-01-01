// Probe 8: closures whose only capture is self or one mutable local; async forwarder (own code).
@inline(never) public func sinkI(_ a: Int, _ b: Int, _ c: Int) -> Int { a &+ b &* c }
public final class Model { public var count: Int = 0; public var limit: Int = 9; public init() {}
  // the closure captures only self: x20 of the forwarder is the Model.
  @inline(never) public func handler() -> (Int) -> Int { { sinkI($0, self.count, self.limit) } }
  @inline(never) public func setter() -> (Int) -> Void { { self.count = $0 } }
}
// one mutable local captured by reference: x20 is the variable's box.
@inline(never) public func counter() -> (Int) -> Int { var c = 0; return { c &+= $0; return sinkI(c, 1, 1) } }
// two captures, for contrast: a context box holding the Model and k.
@inline(never) public func both(_ m: Model, _ k: Int) -> (Int) -> Int { { sinkI($0, m.count, k) } }
// async closure: the forwarder has the async convention.
@inline(never) public func asyncMk(_ k: Int) -> (Int) async -> Int { { await Task.yield(); return sinkI($0, k, 3) } }
