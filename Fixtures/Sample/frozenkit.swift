// A @frozen struct of a library-evolution module.
//
// Lowering exercised: SIL address-only lowering of a resilient struct at
// every function boundary (TypeLowering.cpp handleResilience) against the
// direct lowering of a @frozen one with the same storage.
//
// TRUE behaviour, the same at -Onone, -O and -Osize (llvm-objdump):
//   takeFixed: x0 = f.n, x1 = k        -> returns f.n - 3*k
//   takeSame:  x0 = &s,  x1 = k        -> returns s.n - 5*k   (ldr x8, [x0])
//   makeFixed: returns n + 7 in x0
//   makeSame:  writes n + 9 through x8
//
// Fixed is @frozen: its layout is public ABI, so it travels directly
// (n in x0). SameSize has the same storage but is resilient: outside
// (and across the public boundary of) this module it travels by address.
// takeFixed rendered `return ?` at every level, because nothing told the
// frozen Fixed from the resilient SameSize.
@frozen public struct Fixed {
    public let n: Int
    public init(n: Int) { self.n = n }
}
public struct SameSize {
    public let n: Int
    public init(n: Int) { self.n = n }
}
// TRUE: x0 = f.n, x1 = k. Returns f.n - k*3.
@inline(never) public func takeFixed(_ f: Fixed, _ k: Int) -> Int { f.n &- k &* 3 }
// TRUE: x0 = address of s, x1 = k. Returns s.n - k*5.
@inline(never) public func takeSame(_ s: SameSize, _ k: Int) -> Int { s.n &- k &* 5 }
// TRUE: returns n in x0 directly.
@inline(never) public func makeFixed(_ n: Int) -> Fixed { Fixed(n: n &+ 7) }
// TRUE: indirect result through x8.
@inline(never) public func makeSame(_ n: Int) -> SameSize { SameSize(n: n &+ 9) }
