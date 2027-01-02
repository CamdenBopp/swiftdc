// A call to an instance member a protocol extension adds, where the list
// shows more registers than the member's formals take.
//
// The member's `self` is of the generic type Self, so it is passed by
// address in x20 and never among x0 to x7. After the formals come the
// hidden generic words: the metadata of a generic parameter of the member
// itself, Self's metadata, and the witness tables. Indirect results come
// before the formals.
//
// `useGen`, at every level: the address of t is moved to x20 on entry
// (`mov x20, x0`) and nothing writes x20 before the call, which passes
//     x0 = &u   x1 = k + 43   x2 = Self metadata   x3 = One's metadata
//     x4 = Self: Src          x5 = One: Aux        x20 = &t
// `usePair`: x0 and x1 are the two result buffers, x2 is k + 41, x3 and x4
// the generic words, x20 the address of t. (At -O and -Osize the caller
// does not set x2: `extPair` ignores k.) `usePairInt`: x0 the buffer, x1 =
// k + 42. `useAny` opens the existential and moves the address of its
// payload to x20 before each call.
//
// True behaviour: every one of these calls has the receiver t, in x20. A
// list that shows six, four or two values and no receiver reads as a call
// on nothing.

public protocol Src { func p(_ k: Int) -> Int }
public protocol Aux { func q() -> Int }
extension Src {
    @inline(never)
    public func extGen<U: Aux>(_ u: U, _ k: Int) -> Int { u.q() &+ p(k) }
    @inline(never)
    public func extPair(_ k: Int) -> (Self, Self) { (self, self) }
    @inline(never)
    public func extPairInt(_ k: Int) -> (Self, Int) { (self, p(k)) }
}
public struct One: Src, Aux {
    public var v: Int
    public init(v: Int) { self.v = v }
    public func q() -> Int { v &* 3 }
    public func p(_ k: Int) -> Int { v &+ k }
}

@inline(never)
public func useGen<T: Src>(_ t: T, _ k: Int) -> Int { t.extGen(One(v: 1), k &+ 43) }
@inline(never)
public func usePair<T: Src>(_ t: T, _ k: Int) -> Int { t.extPair(k &+ 41).0.p(1) }
@inline(never)
public func usePairInt<T: Src>(_ t: T, _ k: Int) -> Int { t.extPairInt(k &+ 42).1 }
@inline(never)
public func useAny(_ t: any Src, _ k: Int) -> Int { t.extPairInt(k &+ 51).1 &+ t.extGen(One(v: 2), k &+ 52) }
