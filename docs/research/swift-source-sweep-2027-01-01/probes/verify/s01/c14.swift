// Control for row 14: the same body under a plain name and under an operator
// whose name has `>` after its first character.
// true behaviour of both: returns n*5 (d is in d0 and unused, n is in x0)
precedencegroup Pipe { associativity: left }
infix operator ~> : Pipe
@inline(never) public func tilde(_ d: Double, _ n: Int) -> Int { n &* 5 }
@inline(never) public func ~> (d: Double, n: Int) -> Int { n &* 5 }
