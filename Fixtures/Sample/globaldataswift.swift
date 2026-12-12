// A Swift global variable is storage in __data with a `…vp` symbol;
// beside it the module's __data holds symbols that are no variable (the
// class's metadata, its lazy caches). Sprint 215, X01.
//
// True behaviour: writeTotal stores its argument to `total`.
// makeTally returns a new Tally, reading the class's metadata.
public var total = 7
public final class Tally { public var n = 1; public init() {} }
@inline(never) public func writeTotal(_ value: Int) { total = value }
@inline(never) public func makeTally() -> Tally { Tally() }
