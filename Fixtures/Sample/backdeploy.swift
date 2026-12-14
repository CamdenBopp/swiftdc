// Calls to back-deployed functions (backdeploylib.swift), built for
// macOS 15. At -Onone each call goes to a back-deployment thunk, emitted
// with the function's own type: `tick()` takes nothing and `bump(_:)` one
// pointer. The callers' own arguments are still in x0 and x1 at those
// calls. True renders: `back deployment thunk for BackDeployLib.tick()`
// and `back deployment thunk for BackDeployLib.bump(arg0)`. -O and -Osize
// inline the thunk into an OS-version test.
import BackDeployLib

@available(macOS 15.0, *)
public func useTick(_ a: Int, _ b: Int) -> Int { tick() &+ a &* b }

@available(macOS 15.0, *)
public func useBump(_ p: UnsafeMutablePointer<Int>, _ x: Int) -> Int {
    let k = x &* 3
    return bump(p) &+ k
}
