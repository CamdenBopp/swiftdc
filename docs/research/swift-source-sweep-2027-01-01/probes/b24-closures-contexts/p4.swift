// Probe 4: a closure literal at an opaque abstraction pattern whose natural
// register layout differs from the one it is compiled with.
@_semantics("optimize.sil.specialize.generic.never") @inline(never)
public func gpair<T, U>(_ x: T, _ y: U, _ f: (T, U) -> Int) -> Int { f(x, y) }
@_semantics("optimize.sil.specialize.generic.never") @inline(never)
public func gsink<T>(_ x: T) -> Int { MemoryLayout<T>.size }
@inline(never) public func consume(_ a: Int, _ b: Int) -> Int { a &- b }
@inline(never) public func dsink(_ a: Double) -> Int { Int(a) }

// (Double, Int): compiled with x0 = &a, x1 = &b. Natural: d0 = a, x0 = b.
public func oMixed(_ d: Double, _ i: Int) -> Int { gpair(d, i) { a, b in gsink(a) &+ b } }
// (String, Int) and a capture: compiled with x0 = &a, x1 = &b, x2 = k.
// Natural: x0, x1 = a, x2 = b, x3 = k.
public func oStrInt(_ s: String, _ i: Int, _ k: Int) -> Int { gpair(s, i) { a, b in consume(k, b) } }
// (Int, Int) and a capture, compiled with x0 = &a, x1 = &b, x2 = k. Natural: x0 = a, x1 = b, x2 = k.
public func oIntInt(_ i: Int, _ j: Int, _ k: Int) -> Int { gpair(i, j) { a, b in consume(k, consume(a, b)) } }
// (Int, Double) and a capture: compiled x0 = &a, x1 = &b, x2 = k. Natural: x0 = a, d0 = b, x1 = k.
public func oIntDbl(_ i: Int, _ d: Double, _ k: Int) -> Int { gpair(i, d) { a, b in consume(k, a) &+ dsink(b) } }
