// A struct whose field layout stops early, passed in registers. The layout
// of `ClosedRange<Int8>` is not in this image, so the only field with a
// trusted offset is the one before it. Swift lowers the struct by bytes, not
// by fields: `SS` is { i32, i8, i8 } in one 8-byte unit and travels in ONE
// register, lo in bits 0..31, r.lowerBound in bits 32..39, r.upperBound in
// bits 40..47. That register is not `self.lo`.
//
// True behaviour:
//   SS.h(k)  Int(r.upperBound) - 79 * k: `lsl x8, x1, #16; ...; add x0, x9,
//            x8, asr #56` reads bits 40..47 of x1 and never reads lo.
//   SS.f(k)  Int(lo) - 73 * k: reads the low 32 bits of the same register.
//   RS.f(k)  a - b * k: a and b are whole words, each alone in its own
//            register (x1, x2) whatever follows them, so they stay named.
public struct SS {
    var lo: Int32
    var r: ClosedRange<Int8>
    @inline(never) public func f(_ k: Int) -> Int { Int(lo) &- k &* 73 }
    @inline(never) public func h(_ k: Int) -> Int { Int(r.upperBound) &- k &* 79 }
}
public struct RS {
    var a: Int
    var b: Int
    var r: ClosedRange<Int8>
    @inline(never) public func f(_ k: Int) -> Int { a &- b &* k }
}
