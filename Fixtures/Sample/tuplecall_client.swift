// Sprint #101 / L05-b repro, client module "Cli" (separately compiled, so
// no specialization or inlining across the boundary).
// Fixtures/Sample/build.sh builds both modules at -Onone, -O and -Osize.
// Lowering at the call: x0 = address of a stack slot for result.0 (T = Int),
// x1 = address of a stack copy of the first formal, x2 = the Int formal,
// x3 = metadata for Int; the direct Int comes back in x0.
import Prov
// TRUE: split(k, k+1) -> (k, k+24); returns (k+24) + 9 = k + 33. Does not read result.0.
@inline(never) public func useDirect(_ k: Int) -> Int { split(k, k &+ 1).1 &+ 9 }
// TRUE: returns result.0 (== k, loaded from the buffer) + 5; ignores the direct k+1+23.
@inline(never) public func useBuffer(_ k: Int) -> Int { split(k, k &+ 1).0 &+ 5 }
// TRUE: returns result.0 + result.1 = k + (m + 23).
@inline(never) public func useBoth(_ k: Int, _ m: Int) -> Int { let r = split(k, m); return r.0 &+ r.1 }
// TRUE: flip(m, k) -> (m - 7, k); returns (m - 7) ^ k.
@inline(never) public func useFlip(_ k: Int, _ m: Int) -> Int { let r = flip(m, k); return r.0 ^ r.1 }
@inline(never) public func useBothBuffers(_ k: Int, _ m: Int) -> Int {
    let r = both(k, m); return r.0 &+ r.1
}
@inline(never) public func useSeven(_ k: Int) -> Int {
    let r = seven(k, 1, 2, 3, 4, 5, 6, 7); return r.1
}
@inline(never) public func useFloatStack(_ k: Int) -> Int {
    let r = nineFloats(k, 1, 2, 3, 4, 5, 6, 7, 8, 9); return r.1
}
@inline(never) public func useThrowing(_ k: Int) -> Int {
    guard let r = try? splitThrowing(k, k) else { return -1 }
    return r.1
}
@inline(never) public func useAsync(_ k: Int) async -> Int {
    let r = await splitAsync(k, k); return r.1
}
