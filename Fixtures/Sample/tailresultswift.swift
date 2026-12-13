// A Swift function with a signature that ends each path in a tail call of
// a C function nothing declares. `relayNothing` returns `()`: its exits
// are plain returns whatever `tr_void` or `tr_other` leaves in x0.
@_silgen_name("tr_void") func trVoid(_ x: Int)
@_silgen_name("tr_other") func trOther(_ x: Int)

@inline(never) public func relayNothing(_ x: Int) {
    if x > 3 { trVoid(x) } else { trOther(x) }
}
