// A word-sized integer formal on the stack. The first eight integers are
// x0 to x7; the ninth is the eight bytes at the entry sp, the tenth the
// next eight (swift/docs/ABI/CallingConventionSummary.rst). Stack
// arguments are packed by their own size, so the offset of one is known
// only while every one before it is a whole word.
// Built at -Onone, -O and -Osize; stackscalar.s holds authored bodies.

@inline(never) public func note(_ n: Int) { print(n) }
@inline(never) public func noteD(_ n: Double) { print(n) }

// Returns i, read back after a call.
@inline(never) public func ninth(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                 _ i: Int) -> Int { note(a); return i }
// A leaf: returns i - j, the ninth and the tenth.
@inline(never) public func ninthTenth(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                      _ i: Int, _ j: Int) -> Int { i &- j }
// Passes i on, then b; returns a.
@inline(never) public func passNinth(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                     _ i: Int) -> Int { note(i); note(b); return a }
// i at 0, the ninth Double at 8, j at 16: returns j - i.
@inline(never) public func aroundDouble(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                        _ i: Int, _ d0: Double, _ d1: Double, _ d2: Double, _ d3: Double, _ d4: Double,
                                        _ d5: Double, _ d6: Double, _ d7: Double, _ d8: Double, _ j: Int) -> Int {
    note(a); noteD(d8); return j &- i
}
// A UInt64 ninth: returns i ^ 3. (Each body here differs a little, or
// the function merger folds them into one.)
@inline(never) public func ninthUnsigned(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                         _ i: UInt64) -> UInt64 { note(b); return i ^ 3 }
// A throwing function's ninth: returns i.
@inline(never) public func throwingNinth(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                         _ i: Int) throws -> Int { note(a); return i }
// i is at 0 and t's address at 8: returns i.
@inline(never) public func genericAfter<T>(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                           _ i: Int, _ t: T) -> Int { note(c); return i }

// An Int8 on the stack is one byte; j follows at 8 after padding, which
// is not read from a byte's size here. Returns j + i.
@inline(never) public func afterNarrow(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                       _ i: Int8, _ j: Int) -> Int { note(a); return j &+ Int(i) }
// Two Int32 share the first word; j is at 8, not 16. Returns j + i + k.
@inline(never) public func afterTwoNarrow(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                          _ i: Int32, _ k: Int32, _ j: Int) -> Int { note(a); return j &+ Int(i) &+ Int(k) }
// A Float on the stack is four bytes. Returns j.
@inline(never) public func afterFloat(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                      _ f0: Float, _ f1: Float, _ f2: Float, _ f3: Float, _ f4: Float, _ f5: Float,
                                      _ f6: Float, _ f7: Float, _ f8: Float, _ j: Int) -> Int { note(d); return j }
// t's address is the ninth word, at 0; i is at 8. A generic value's
// place on the stack is not read here. Returns i.
@inline(never) public func genericBefore<T>(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                            _ t: T, _ i: Int) -> Int { note(e); return i }
