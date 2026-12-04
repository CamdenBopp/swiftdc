// A full-width division lowers to compiler-rt's 128-bit helpers, whose
// names are reserved to the implementation: `__divti3(ti_int a, ti_int
// b)` takes the dividend in x0:x1 and the divisor in x2:x3.
//
// signedQuotient: `bl ___divti3` with x0 = lo, x1 = hi, x2 = d and
// x3 = d >> 63 (the divisor sign-extended). True: returns
// d.dividingFullWidth((hi, lo)).quotient.
// unsignedQuotient: `bl ___udivti3` with x0 = lo, x1 = hi, x2 = d and
// x3 = 0. True: returns d.dividingFullWidth((hi, lo)).quotient.
@inline(never) public func signedQuotient(_ hi: Int, _ lo: UInt, _ d: Int) -> Int {
    d.dividingFullWidth((high: hi, low: lo)).quotient
}

@inline(never) public func unsignedQuotient(_ hi: UInt, _ lo: UInt, _ d: UInt) -> UInt {
    d.dividingFullWidth((high: hi, low: lo)).quotient
}
