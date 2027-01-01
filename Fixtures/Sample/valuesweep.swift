// Small value and naming shapes from the Swift source sweep (rows 62 to 66
// and 69). One file because each is a few lines; each part names its
// lowering and the true behaviour.
public var gInt = 0
public var gAnyBox: Any = 0
public var gTwo: (UInt64, UInt64) = (0, 0)

// ---- Signed division of UInt bit patterns (row 69) ----------------------
// `Int(bitPattern:)` is free, so the only trace of the signed view is the
// instruction: `sdiv` (or, by a constant at -O, `smulh; asr; add ..., lsr
// #63`), and `sdiv; msub` for the remainder. The parameters are UInt.
//   sdivOnUInts(.max, 2) == 0, where UInt.max / 3 is 0x5555555555555555.
//   sdivK(.max) == 0, where UInt.max / 7 is 0x2492492492492492.
//   sremOnUInts(.max, 4) == .max (-1 % 5), where UInt.max % 5 is 0.
@inline(never) public func sdivOnUInts(_ a: UInt, _ b: UInt) -> UInt {
    UInt(bitPattern: Int(bitPattern: a) / Int(bitPattern: b | 1))
}
@inline(never) public func sdivK(_ a: UInt) -> UInt { UInt(bitPattern: Int(bitPattern: a) / 7) }
@inline(never) public func sremOnUInts(_ a: UInt, _ b: UInt) -> UInt {
    UInt(bitPattern: Int(bitPattern: a) % Int(bitPattern: b | 1))
}
// The three that must not change: `udiv` on UInt is a plain `/`, `sdiv` on
// Int is a plain `/`, and `udiv` on Int carries the unsigned mark.
// At -O and -Osize `sdivOnUInts` and `udivOnUInts` are the same code as
// `sdivOnInts` and `udivOnInts`, and each is emitted as a branch to it:
// there `sdivK` and `sremOnUInts` carry the signed operation.
@inline(never) public func udivOnUInts(_ a: UInt, _ b: UInt) -> UInt { a / (b | 1) }
@inline(never) public func sdivOnInts(_ a: Int, _ b: Int) -> Int { a / (b | 1) }
@inline(never) public func udivOnInts(_ a: Int, _ b: Int) -> Int {
    Int(bitPattern: UInt(bitPattern: a) / UInt(bitPattern: b | 1))
}

// ---- A read through a PartialKeyPath (row 62) ---------------------------
// `swift_getAtPartialKeyPath(x0 = &root, x1 = key path)`, the `Any` result
// through x8. No metadata register: Root comes from the key path's class.
// z (and y) stay live in x2 (and x3) across the call.
public struct Q { public var a: Int; public var b: Int }
@inline(never) public func getPartial(_ q: Q, _ k: PartialKeyPath<Q>, _ z: Int) -> Any { q[keyPath: k] }
@inline(never) public func getPartialLive(_ q: Q, _ k: PartialKeyPath<Q>, _ z: Int, _ y: Int) -> Int {
    (q[keyPath: k] as? Int ?? 0) &+ z &+ y
}

// ---- Two integers that are not one small string (row 63) ----------------
// `vs_two` has a C name and so no signature: the call is laid out from the
// two registers its body reads. x1 = 0xE1 << 56 has a small string's top
// byte (ASCII, count 1), but x0 = 0x4142434445464748 has seven nonzero
// bytes past that count, which no small string has. The pair is two
// integers. `pairCouldBeSmall` passes (72, 0xE1 << 56): the same bits as
// the String "H".
@_silgen_name("vs_two") @inline(never) public func vsTwo(_ a: UInt64, _ b: UInt64) { gTwo = (a, b) }
public func pairNotSmall() { vsTwo(0x4142_4344_4546_4748, 0xE100_0000_0000_0000) }
public func pairCouldBeSmall() { vsTwo(72, 0xE100_0000_0000_0000) }

// ---- Functions that only share the array intrinsics' names (row 64) -----
// Each is an ordinary call. `callsLookalikeFinalize(x)` returns x + 6 and
// adds x to gInt; `callsLookalikeAllocate` passes `use` a Pool, not an
// array.
public struct Pool { public var n: Int }
@inline(never) public func my_allocateUninitializedArrayPool(_ n: Int) -> Pool { gInt &+= n; return Pool(n: n &* 2) }
@inline(never) public func log_finalizeUninitializedArrayCount(_ n: Int) -> Int { gInt &+= n; return n &+ 1 }
@inline(never) public func use(_ p: Pool) { gInt = p.n }
public func callsLookalikeAllocate(_ x: Int) { use(my_allocateUninitializedArrayPool(3)) }
public func callsLookalikeFinalize(_ x: Int) -> Int { log_finalizeUninitializedArrayCount(x) &+ 5 }
// A lookalike whose result is a pointer the caller stores through at the
// offset an array's first element has (`str x, [x0, #0x20]`): the store is
// a store through a call result, not an element of a literal.
@inline(never) public func buf_allocateUninitializedArrayRaw(_ n: Int) -> UnsafeMutablePointer<Int> { .allocate(capacity: n) }
public func storesThroughLookalike(_ x: Int) -> UnsafeMutablePointer<Int> {
    let p = buf_allocateUninitializedArrayRaw(8); p[4] = x; return p
}

// ---- An array literal of bytes (row 65) ---------------------------------
// -Onone: `_allocateUninitializedArray(2)`, then `strb w8, [x0, #0x20]`
// and `strb w8, [x0, #0x21]`: one byte each. Element 0 is x & 0xff.
@inline(never) public func sinkU8(_ a: [UInt8]) { gAnyBox = a }
public func litTrunc(_ x: Int) { sinkU8([UInt8(truncatingIfNeeded: x), 2]) }

// ---- An array literal of five 40-byte elements (row 66) -----------------
// -Onone: element 0 is built in place by five word stores at 0x20 to 0x40
// (the five fields of one Five), and elements 1 to 4 arrive by `memcpy` to
// the buffer at 0x48, 0x70, 0x98 and 0xc0. Five stores, five elements, and
// the stores are one element.
public struct Five {
    public var a: Int, b: Int, c: Int, d: Int, e: Int
    @_transparent public init(a: Int, b: Int, c: Int, d: Int, e: Int) {
        self.a = a; self.b = b; self.c = c; self.d = d; self.e = e
    }
}
@inline(never) public func makeFive(_ x: Int) -> Five { Five(a: x, b: gInt, c: x, d: x, e: x) }
@inline(never) public func sinkFives(_ a: [Five]) { gAnyBox = a }
public func litFives(_ x: Int) {
    sinkFives([Five(a: x, b: 7, c: 8, d: 9, e: 10), makeFive(1), makeFive(2), makeFive(3), makeFive(4)])
}
// The control: five Ints, five word stores, one element each.
@inline(never) public func sinkInts(_ a: [Int]) { gAnyBox = a }
public func litInts(_ x: Int) { sinkInts([x, 7, 8, 9, 10]) }
