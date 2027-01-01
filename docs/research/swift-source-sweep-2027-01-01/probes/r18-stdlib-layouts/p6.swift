// Probe 6: a user function whose name contains the array intrinsic's name.
public var gInt = 0
public struct Pool { public var n: Int }
@inline(never) public func my_allocateUninitializedArrayPool(_ n: Int) -> Pool { gInt &+= n; return Pool(n: n &* 2) }
@inline(never) public func log_finalizeUninitializedArrayCount(_ n: Int) -> Int { gInt &+= n; return n &+ 1 }
@inline(never) public func use(_ p: Pool) { gInt = p.n }
public func callsLookalike(_ x: Int) { use(my_allocateUninitializedArrayPool(3)) }
public func callsLookalike2(_ x: Int) -> Int { log_finalizeUninitializedArrayCount(x) &+ 5 }
