// Client of FrozenKit, a separate image.
import FrozenKit
// TRUE: calls takeFixed(Fixed(n: a), b): x0 = a, x1 = b.
@inline(never) public func useFixed(_ a: Int, _ b: Int) -> Int {
    takeFixed(Fixed(n: a), b) &+ 11
}
// TRUE: calls takeSame(&temp, b): x0 = address of a SameSize built by init, x1 = b.
@inline(never) public func useSame(_ a: Int, _ b: Int) -> Int {
    takeSame(SameSize(n: a), b) &+ 13
}
// TRUE: f arrives directly in x0, k in x1.
@inline(never) public func passFixed(_ f: Fixed, _ k: Int) -> Int { takeFixed(f, k &+ 17) }
// TRUE: s arrives by address in x0, k in x1.
@inline(never) public func passSame(_ s: SameSize, _ k: Int) -> Int { takeSame(s, k &+ 19) }
// TRUE: f.n read directly from x0.
@inline(never) public func readFixed(_ f: Fixed, _ k: Int) -> Int { f.n &+ k }
// TRUE: s.n read through the getter, self by address.
@inline(never) public func readSame(_ s: SameSize, _ k: Int) -> Int { s.n &+ k }
