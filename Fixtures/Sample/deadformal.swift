// Sprint C07-b. When a function never reads one of its formals, the
// optimizer makes a clone without it (FunctionSignatureOpts) and names
// the clone `function signature specialization <Arg[n] = Dead> of …`.
// The name still prints the original's signature. The clone has no
// register for the dead formal, so each one after it moves down:
//
//     <Arg[0] = Dead> of f(Int, Int):  x0 is `live`, the second formal
//
// The functions are internal, so the clone is made, and `@inline(never)`
// keeps the calls. Built at -O.

@inline(never) func f(_ unused: Int, _ live: Int) -> Int { live &* 23 }
// The dead formal is in the middle. Returns a - c.
@inline(never) func g(_ a: Int, _ unused: Int, _ c: Int) -> Int { a &- c }
// Two dead formals. Returns live ^ 9.
@inline(never) func h(_ u1: Int, _ u2: Int, _ live: Int) -> Int { live ^ 9 }
// A dead Double gives up a v register, and the Doubles after it move
// down their own bank: x is d0. Returns the bits of x, plus k.
@inline(never) func d(_ unused: Double, _ x: Double, _ k: Int) -> Int { Int(bitPattern: UInt(x.bitPattern)) &+ k }

// A dead String gives up both of its registers: live is x0. Returns live + 31.
@inline(never) func s(_ unused: String, _ live: Int) -> Int { live &+ 31 }
// Control: the clone's formals are not placed. A tuple formal is one
// argument per element, so `Arg[n]` does not count formals here.
@inline(never) func t(_ unused: (a: Int, b: Int), _ live: Int) -> Int { live &- 37 }

@inline(never) public func useF(_ x: Int) -> Int { f(x &+ 1, x &+ 2) }
@inline(never) public func useG(_ x: Int) -> Int { g(x &+ 1, x &+ 2, x &+ 3) }
@inline(never) public func useH(_ x: Int) -> Int { h(x, x, x &+ 5) }
@inline(never) public func useD(_ x: Int) -> Int { d(1.5, 2.5, x) }
@inline(never) public func useS(_ x: Int) -> Int { s("unused", x) }
@inline(never) public func useT(_ x: Int) -> Int { t((a: x, b: x), x &+ 7) }
