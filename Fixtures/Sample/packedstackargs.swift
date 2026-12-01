// Narrow stack arguments. Apple arm64 packs each stack argument at the
// next offset its own size aligns, where AAPCS64 would give each eight
// bytes (swift/docs/ABI/CallingConventionSummary.rst): behind eight Ints
// in x0 to x7, a UInt8, a UInt16, a UInt32 and a UInt8 are at sp, sp + 2,
// sp + 4 and sp + 8. A call's argument is read from the store that begins
// at its own offset with its own width.
// Built at -Onone, -O and -Osize.

@inline(never) public func note(_ n: Int) { print(n) }

// Every formal is used, so no specialization drops one.
@inline(never) public func packed(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                  _ p: UInt8, _ q: UInt16, _ r: UInt32, _ s: UInt8) -> Int {
    note(a &+ b &+ c &+ d &+ e &+ f &+ g &+ h)
    return Int(p) &+ Int(q) &* 3 &+ Int(r) &* 5 &+ Int(s) &* 7
}
@inline(never) public func aligned(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                   _ p: UInt8, _ q: UInt16, _ r: UInt32, _ k: Int) -> Int {
    note(a &+ b &+ c &+ d &+ e &+ f &+ g &+ h &+ 1)
    return Int(p) &+ Int(q) &+ Int(r) &+ k
}
@inline(never) public func holed(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                 _ p: UInt8, _ r: UInt32) -> Int {
    note(a &+ b &+ c &+ d &+ e &+ f &+ g &+ h &+ 2)
    return Int(p) &+ Int(r)
}
@inline(never) public func halves(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                  _ w: UInt32, _ x: UInt16, _ y: UInt16) -> Int {
    note(a &+ b &+ c &+ d &+ e &+ f &+ g &+ h &+ 3)
    return Int(w) &+ Int(x) &+ Int(y)
}

// packed(…, p, q, r, s): four stores at sp, sp + 2, sp + 4 and sp + 8.
@inline(never) public func callPacked(_ p: UInt8, _ q: UInt16, _ r: UInt32, _ s: UInt8) -> Int {
    packed(1, 2, 3, 4, 5, 6, 7, 8, p, q, r, s)
}
// The same with an Int behind the narrow three, at sp + 8.
@inline(never) public func callAligned(_ p: UInt8, _ q: UInt16, _ r: UInt32, _ k: Int) -> Int {
    aligned(1, 2, 3, 4, 5, 6, 7, 8, p, q, r, k)
}
// A hole between sp + 1 and sp + 4, which no store fills.
@inline(never) public func callHoled(_ p: UInt8, _ r: UInt32) -> Int {
    holed(1, 2, 3, 4, 5, 6, 7, 8, p, r)
}
// Two constant UInt16s side by side: optimized, one four-byte store at
// sp + 4 writes both, and neither is read from it.
@inline(never) public func callHalves(_ w: UInt32) -> Int {
    halves(1, 2, 3, 4, 5, 6, 7, 8, w, 0x1111, 0x2222)
}
