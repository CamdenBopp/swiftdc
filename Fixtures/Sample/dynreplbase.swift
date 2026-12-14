// Sprint 224 (U01-a): the link entry of a `dynamic` function.
// value's entry asks the runtime for a replacement through its link
// entry, the symbol `…TX` ("dynamically replaceable variable for
// value"), and runs its own body only when there is none:
//   adrp/add x0, <variable for value>; adrp/add x1, value
//   bl swift_getFunctionReplacement; cbz x0, original; br x0
// dynreplprovider.swift replaces it from another image. gPlain is an
// ordinary global beside it and keeps its plain name.
public var gPlain = 5
public dynamic func value(_ x: Int) -> Int { x &+ 1 }
@inline(never) public func caller(_ x: Int) -> Int { value(x) &* 2 }
@inline(never) public func readPlain() -> Int { gPlain &+ 3 }
