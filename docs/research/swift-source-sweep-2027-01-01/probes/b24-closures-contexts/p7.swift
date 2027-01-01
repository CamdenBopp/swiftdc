// Probe 7: thin closure literals at an opaque pattern that hand a formal's
// address on, at -O, where no forwarder hides the body.
@_semantics("optimize.sil.specialize.generic.never") @inline(never)
public func gpair<T, U>(_ x: T, _ y: U, _ f: (T, U) -> Int) -> Int { f(x, y) }
@_semantics("optimize.sil.specialize.generic.never") @inline(never)
public func gtriple<T, U, V>(_ x: T, _ y: U, _ z: V, _ f: (T, U, V) -> Int) -> Int { f(x, y, z) }
public var last: Any = 0
@_semantics("optimize.sil.specialize.generic.never") @inline(never)
public func gsink<T>(_ x: T) -> Int { last = x; return 1 }
@_semantics("optimize.sil.specialize.generic.never") @inline(never)
public func gpeek<T>(_ x: borrowing T) -> Int { MemoryLayout.size(ofValue: x) }
@inline(never) public func consume(_ a: Int, _ b: Int) -> Int { a &- b }

// (String, String): x0 = &a, x1 = &b. Natural: x0, x1 = a; x2, x3 = b.
public func ss(_ s: String, _ t: String) -> Int { gpair(s, t) { a, b in gsink(b) } }
public func ssPeek(_ s: String, _ t: String) -> Int { gpair(s, t) { a, b in gpeek(b) } }
// (Double, Int, String): x0 = &d, x1 = &i, x2 = &s. Natural: d0, x0 = i, x1, x2 = s.
public func dis(_ d: Double, _ i: Int, _ s: String) -> Int { gtriple(d, i, s) { a, b, c in gpeek(b) &+ gpeek(c) } }
// ([Int], [Int]) one-pointer formals: x0 = &a, x1 = &b. Natural: x0 = a, x1 = b.
public func aa(_ s: [Int], _ t: [Int]) -> Int { gpair(s, t) { a, b in gpeek(b) &+ a.count } }
// (Int, Int): x0 = &a, x1 = &b; the sum compares addresses if read as values
public func ii(_ i: Int, _ j: Int) -> Int { gpair(i, j) { a, b in consume(b, a) } }
