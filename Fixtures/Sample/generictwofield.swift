// A generic struct of two fields returned by a specialization comes back in
// x0 and x1, one field in each. `bl makeGenericPair<Int>; add x0, x0, x19`
// is `makeGenericPair(n).a &+ m`: x0 alone is the first field, never the
// whole call. The printed result type, `GenericPair<A, A>`, has no layout
// until its parameters are substituted.

public struct GenericPair<A, B> {
    public var a: A
    public var b: B
}

@inline(never)
public func makeGenericPair<T: FixedWidthInteger>(_ t: T) -> GenericPair<T, T> {
    GenericPair(a: t &* 3, b: t &+ 11)
}

// True: makeGenericPair(n).a &+ m
@inline(never)
public func firstOfGenericPair(_ n: Int, _ m: Int) -> Int { makeGenericPair(n).a &+ m }

// True: makeGenericPair(n).b &+ m
@inline(never)
public func secondOfGenericPair(_ n: Int, _ m: Int) -> Int { makeGenericPair(n).b &+ m }

// A generic struct of one field is that field's register.
public struct GenericOne<A> {
    public var v: A
}

@inline(never)
public func makeGenericOne<T: FixedWidthInteger>(_ t: T) -> GenericOne<T> {
    GenericOne(v: t &* 5)
}

// True: makeGenericOne(n).v &+ m
@inline(never)
public func valueOfGenericOne(_ n: Int, _ m: Int) -> Int { makeGenericOne(n).v &+ m }
