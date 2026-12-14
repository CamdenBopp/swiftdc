// A witness call in a body that function merging shares (merged-body-type-
// names). useP and useR are the same code, so at -O useR branches to useP,
// which branches to `merged useP` (`…Tm`), named after the one LLVM kept.
// TRUE: the merged body calls word 1 of whichever table it is handed, P's
// from useP and R's from useR: no single requirement. useQ is its own body
// and calls Q.q.
public protocol P { func p() -> Int }
public protocol R { func r() -> Int }
public protocol Q { func q() -> Int }
@inline(never) public func useP(_ x: any P) -> Int { x.p() }
@inline(never) public func useR(_ x: any R) -> Int { x.r() }
@inline(never) public func useQ(_ x: any Q) -> Int { x.q() &* 3 }
