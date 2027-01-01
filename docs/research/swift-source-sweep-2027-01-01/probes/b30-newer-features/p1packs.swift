// Probe 1: variadic generics. My own reduction.
public protocol Shown { func show() -> Int }
extension Int: Shown { public func show() -> Int { self } }
extension String: Shown { public func show() -> Int { count } }

@inline(never) public func sink(_ x: Int) { print(x) }

// pack of values + shape + metadata pack + witness pack
@inline(never)
public func total<each T: Shown>(_ xs: repeat each T) -> Int {
    var s = 0
    repeat s += (each xs).show()
    return s
}

// scalar formal AFTER a pack formal: where does `tail` live?
@inline(never)
public func packThenInt<each T>(_ xs: repeat each T, tail: Int) -> Int {
    var n = 0
    repeat (_ = each xs, n += 1)
    return n &+ tail
}

// scalar formals before and after a pack
@inline(never)
public func around<each T>(_ a: Int, _ xs: repeat each T, last b: Int) -> Int {
    return a &* 1000 &+ b
}

// callers with concrete packs
@inline(never) public func callTotal(_ a: Int, _ b: String) -> Int {
    total(a, b, a)
}
@inline(never) public func callPackThenInt(_ a: Int, _ b: String) -> Int {
    packThenInt(a, b, tail: 77)
}
@inline(never) public func callAround(_ s: String) -> Int {
    around(5, s, s, last: 9)
}
@inline(never) public func callEmpty() -> Int {
    packThenInt(tail: 42)
}

// tuple of pack returned
@inline(never)
public func tupled<each T>(_ xs: repeat each T) -> (repeat each T) {
    (repeat each xs)
}

public struct Bag<each T> {
    public var items: (repeat each T)
    public var count: Int
    public init(_ xs: repeat each T) { items = (repeat each xs); count = 3 }
    @inline(never) public func size() -> Int { count }
}
@inline(never) public func useBag(_ a: Int, _ b: String) -> Int {
    let g = Bag(a, b)
    return g.size()
}
