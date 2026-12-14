// A Swift.Int128 or UInt128 is one native 128-bit integer. On arm64 it
// takes two consecutive integer registers, and the pair may start at an
// odd register. When only x7 is left, neither half goes there: the whole
// value goes to the stack at a 16-byte boundary and x7 stays unused
// (AArch64CallingConvention.td, the Darwin convention's split i64 rules).
//
// Every argument is read, so -O keeps each signature: n is handed to
// `keep`, which is never inlined. Each body differs, so the function
// merger folds none of them.
// Built at -Onone and -O.

nonisolated(unsafe) public var kept: UInt128 = 0
@inline(never) public func keep(_ n: UInt128) { kept = n }
@inline(never) public func keepSigned(_ n: Int128) { kept = UInt128(truncatingIfNeeded: n) }

// n is x0 and x1, k is x2. Returns k + 1.
@inline(never) public func early(_ n: UInt128, _ k: UInt64) -> UInt64 {
    keep(n); return k &+ 1
}

// a is x0, n is x1 and x2 (an odd start), k is x3. Returns k + a.
@inline(never) public func odd(_ a: UInt64, _ n: Int128, _ k: UInt64) -> UInt64 {
    keepSigned(n); return k &+ a
}

// Six words fill x0 to x5, n is x6 and x7, k is the first stack word.
// Returns k ^ (a + b + c + d + e + f).
@inline(never) public func fits(_ a: UInt64, _ b: UInt64, _ c: UInt64, _ d: UInt64, _ e: UInt64, _ f: UInt64,
                                _ n: UInt128, _ k: UInt64) -> UInt64 {
    keep(n); return k ^ (a &+ b &+ c &+ d &+ e &+ f)
}

// Seven words fill x0 to x6. x7 stays unused: n is at [sp] and [sp, #8],
// and k is at [sp, #16]. Returns k - (a + b + c + d + e + f + g).
@inline(never) public func edge(_ a: UInt64, _ b: UInt64, _ c: UInt64, _ d: UInt64, _ e: UInt64, _ f: UInt64,
                                _ g: UInt64, _ n: Int128, _ k: UInt64) -> UInt64 {
    keepSigned(n); return k &- (a &+ b &+ c &+ d &+ e &+ f &+ g)
}

// i is at [sp]. n is aligned to 16 bytes: [sp, #16] and [sp, #24]. k is at
// [sp, #32]. Returns (k * 3) + i + (a | b | c | d | e | f | g | h).
@inline(never) public func deep(_ a: UInt64, _ b: UInt64, _ c: UInt64, _ d: UInt64, _ e: UInt64, _ f: UInt64,
                                _ g: UInt64, _ h: UInt64, _ i: UInt64, _ n: UInt128, _ k: UInt64) -> UInt64 {
    keep(n); return k &* 3 &+ i &+ (a | b | c | d | e | f | g | h)
}

// Control: a one-byte stack argument before n. The packed offset of what
// follows is not read here, so k is not placed. Returns k + 7.
@inline(never) public func afterNarrow(_ a: UInt64, _ b: UInt64, _ c: UInt64, _ d: UInt64, _ e: UInt64, _ f: UInt64,
                                       _ g: UInt64, _ h: UInt64, _ i: UInt8, _ n: UInt128, _ k: UInt64) -> UInt64 {
    keep(n); return k &+ 7 &+ UInt64(i) &+ (a & b & c & d & e & f & g & h)
}

// Control: the result is the whole 128-bit value, in x0 and x1. No one
// register is it. Returns n + 1.
@inline(never) public func identity(_ n: UInt128) -> UInt128 { n &+ 1 }
