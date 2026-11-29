// A function value is two words, the function and its context, in two
// integer registers: in apply(a, f, b), a is x0, f is x1 and x2, b is x3.
// A @convention(c) function is its one pointer.
//
// True behaviour: forward(a, f, b) is f(a) + b * 3 + 1; forwardKept is
// f(a + 1) - b + 2; named(a, b) is a * 3 + b * 3 + 4; forwardC(a, f, b)
// is f(a) + b * 5 + 6.
@inline(never) public func apply(_ a: Int, _ f: (Int) -> Int, _ b: Int) -> Int { f(a) &+ b &* 3 }
@inline(never) public func keep(_ a: Int, _ f: @escaping (Int) -> Int, _ b: Int) -> Int { f(a &+ 1) &- b }
@inline(never) public func triple(_ x: Int) -> Int { x &* 3 }

// Passes a function value it received on: f in x1 and x2, b in x3.
@inline(never) public func forward(_ a: Int, _ f: (Int) -> Int, _ b: Int) -> Int { apply(a, f, b) &+ 1 }
@inline(never) public func forwardKept(_ a: Int, _ f: @escaping (Int) -> Int, _ b: Int) -> Int { keep(a, f, b) &+ 2 }
// Passes a named function: its address and a null context.
@inline(never) public func named(_ a: Int, _ b: Int) -> Int { apply(a, triple, b) &+ 4 }

@inline(never) public func applyC(_ a: Int, _ f: @convention(c) (Int) -> Int, _ b: Int) -> Int { f(a) &+ b &* 5 }
@inline(never) public func forwardC(_ a: Int, _ f: @convention(c) (Int) -> Int, _ b: Int) -> Int { applyC(a, f, b) &+ 6 }
