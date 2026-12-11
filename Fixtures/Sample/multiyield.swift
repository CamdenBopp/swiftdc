// A `_read` ramp whose yield has several pieces (sprint 209, O07-b). The
// continuation is x0; each piece follows in order, integers in x1, x2, …
// and floating point in d0, …; a yield too large for the registers is
// one address in x1.
//
//   ldr x2, [x20, #0x20]      <- self.c, the second piece
//   adrp x0, …; add x0, x0, … <- the continuation
//   mov x1, x19               <- self.a, the first piece, loaded earlier
//   ret
//
// True behaviour: Holder.pair yields (a, c). Holder.triple yields
// (a, c, d). Holder.halfComputed yields (a, twice()) and
// Holder.firstComputed (twice(), a). Holder.intAndPointer yields (a, raw),
// a pointer in x2 that is no integer word. Holder.intAndReal
// yields (a, b) with b in d0. Holder.mixed yields a struct of Int,
// Double, Int. Holder.wide yields a five-word struct by address.
public struct Mixed { public var a: Int; public var b: Double; public var c: Int }
public struct Wide { public var a: Int; public var b: Int; public var c: Int; public var d: Int; public var e: Int }

public final class Holder {
    var a = 1
    var b = 2.5
    var c = 3
    var d = 4
    var e = 5
    var raw = UnsafeRawPointer(bitPattern: 16)!

    public var pair: (Int, Int) { _read { let value = (a, c); yield value } }
    public var triple: (Int, Int, Int) { _read { let value = (a, c, d); yield value } }
    public var halfComputed: (Int, Int) { _read { let value = (a, twice()); yield value } }
    public var firstComputed: (Int, Int) { _read { let value = (twice(), a); yield value } }
    public var intAndPointer: (Int, UnsafeRawPointer) { _read { let value = (a, raw); yield value } }
    public var intAndReal: (Int, Double) { _read { let value = (a, b); yield value } }
    public var mixed: Mixed { _read { yield Mixed(a: a, b: b, c: c) } }
    public var wide: Wide { _read { yield Wide(a: a, b: c, c: d, d: e, e: a) } }

    @inline(never) func twice() -> Int { c &* 2 }
}
