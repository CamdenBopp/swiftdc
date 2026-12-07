// A generic result written only on the success outcome. The result buffer
// arrives in x8; a throw leaves it uninitialized (error in x21). At -O the
// success copy and the throw reach one shared epilogue `ret`, so the join
// over both paths knows nothing of the buffer.
//
// TRUE:
//   pick(x, fail)     throws E.bad if fail, else result = copy of x
//   guarded(x, n)     throws E.bad if n <= 0, else result = copy of x
//   afterCheck(x, n)  try check(n) (may throw), then result = copy of x
//   either(c, x, y)   result = copy of x if c, else copy of y: two copy
//                     sites, so no single buffer state is claimed
public enum E: Error { case bad }

@inline(never) public func check(_ n: Int) throws { if n < 0 { throw E.bad } }
@inline(never) public func pick<T>(_ x: T, _ fail: Bool) throws -> T {
    if fail { throw E.bad }
    return x
}
@inline(never) public func guarded<T>(_ x: T, _ n: Int) throws -> T {
    guard n > 0 else { throw E.bad }
    return x
}
@inline(never) public func afterCheck<T>(_ x: T, _ n: Int) throws -> T {
    try check(n)
    return x
}
@inline(never) public func either<T>(_ c: Bool, _ x: T, _ y: T) throws -> T {
    if c { return x }
    return y
}
