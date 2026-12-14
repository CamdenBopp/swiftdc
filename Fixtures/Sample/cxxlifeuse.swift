// Swift callers of C++ types with nontrivial lifetimes (cxxlife/).
// `owned` gets its value in a stack slot through x8 and destroys that
// slot: `Owned::~Owned` takes the slot's address and nothing else.
// `copyOwned` constructs one value, copy-constructs a second from it,
// passes the copy's address to `useOwned`, then destroys the copy and
// the original, in that order.
// `constructTiny` reads back a four-byte field: not a whole word of the
// slot. `refilled` reads its slot back after `refill`, which is no
// constructor.
import CxxLife

@inline(never) public func construct(_ x: Int) -> Int { Made(x).n }
@inline(never) public func constructTiny(_ x: Int32) -> Int32 { Tiny(x).n }
@inline(never) public func refilled(_ x: Int) -> Int { var m = Made(x); refill(&m); return m.n }
@inline(never) public func pair(_ x: Int) -> Int { let p = makePair(x); return p.a + p.b }
@inline(never) public func owned(_ x: Int) -> Int { let o = makeOwned(x); return o.n }
@inline(never) public func copyOwned(_ x: Int) -> Int { let o = Owned(x); let c = o; return useOwned(c) + o.n }
