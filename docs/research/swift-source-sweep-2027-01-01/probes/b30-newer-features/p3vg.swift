// Probe 3: integer generic parameters, InlineArray, Span. My own reduction.
@inline(never) public func note(_ x: Int) { print(x) }

public struct Vec<let N: Int> {
    public var store: InlineArray<N, Int>
    public var extra: Int
    @inline(never) public func width() -> Int { N }
    @inline(never) public func extraPlus() -> Int { extra &+ N }
}

// value generic as a function's own parameter: N is passed where metadata would be
@inline(never) public func width<let N: Int>(_ v: borrowing Vec<N>, _ k: Int) -> Int { N &+ k }

// concrete InlineArray by value: 4 Ints. How is it passed?
@inline(never) public func sum4(_ a: InlineArray<4, Int>, _ k: Int) -> Int {
    a[0] &+ a[1] &+ a[2] &+ a[3] &+ k
}
@inline(never) public func make4(_ x: Int) -> InlineArray<4, Int> { [x, x &+ 1, x &+ 2, x &+ 3] }
@inline(never) public func make2(_ x: Int) -> InlineArray<2, Int> { [x, x &+ 1] }
@inline(never) public func sum2(_ a: InlineArray<2, Int>, _ k: Int) -> Int { a[0] &+ a[1] &+ k }

public struct Small { public var a: InlineArray<2, Int32>; public var b: Int
    @inline(never) public func second() -> Int { Int(a[1]) &+ b } }

@inline(never) public func callers(_ x: Int) -> Int {
    let a = make4(x)
    let b = make2(x)
    let v = Vec<3>(store: [1, 2, 3], extra: x)
    return sum4(a, 7) &+ sum2(b, 9) &+ width(v, 11) &+ v.width() &+ v.extraPlus()
}

// Span: pointer + count, ~Escapable
@inline(never) public func spanSum(_ s: Span<Int>, _ k: Int) -> Int {
    var t = k
    for i in s.indices { t &+= s[i] }
    return t
}
@inline(never) public func spanCount(_ s: Span<Int>) -> Int { s.count }
@inline(never) public func useSpan(_ a: [Int]) -> Int { spanSum(a.span, 5) &+ spanCount(a.span) }
