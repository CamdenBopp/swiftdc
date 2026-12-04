// A subscript accessor's printed type, `Pair.subscript.setter : (Swift.Int)
// -> Swift.Int`, is the subscript's, not the accessor's convention.
// The setter is `(newValue, indices…) -> ()` with self's address in x20:
// `cbz x1, …; str x0, [x20, #8]; ret` stores x0 (newValue) by the index in
// x1 and returns nothing. A struct's nonmutating getter takes its index in
// x0 and self's words after it, never in x20 (`cmp x0, #0; csel x0, x1,
// x2, eq`). The modify coroutine takes its frame buffer in x0 and the
// index in x1.
public struct Pair {
    public var a: Int, b: Int
    public init(a: Int, b: Int) { self.a = a; self.b = b }
    // true: get returns i == 0 ? a : b; set stores newValue in a when i == 0, else in b
    public subscript(i: Int) -> Int {
        @inline(never) get { i == 0 ? a : b }
        @inline(never) set { if i == 0 { a = newValue } else { b = newValue } }
    }
    // true: returns a &* k &+ b
    public subscript(scaled k: Int) -> Int { @inline(never) get { a &* k &+ b } }
}

public final class Store {
    public var v: [Int] = [0, 0]
    // true: get returns v[i]; set stores newValue at v[i]
    public subscript(i: Int) -> Int {
        @inline(never) get { v[i] }
        @inline(never) set { v[i] = newValue }
    }
}

// true: sets p[1] to x through the setter, then returns p.a
@inline(never) public func put(_ p: inout Pair, _ x: Int) -> Int { p[1] = x; return p.a }
