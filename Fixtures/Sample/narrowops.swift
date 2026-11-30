// A narrow integer result built by an operation on a W register.
//
// A UInt32 or UInt16 result is the low bits of x0; nothing is promised
// above them. Each function here computes those bits exactly:
// `rev w0, w0`, `rev16 w0, w0`, and a shift by a register (`lsl w0, w0,
// w1`, which the machine takes modulo the register's width).

/// The four bytes of a, reversed.
@inline(never) public func swap32(_ a: UInt32) -> UInt32 { a.byteSwapped }
/// The two bytes of a, swapped.
@inline(never) public func swap16(_ a: UInt16) -> UInt16 { a.byteSwapped }
/// a shifted left by n modulo 32, the low 32 bits.
@inline(never) public func shl32(_ a: UInt32, _ n: UInt32) -> UInt32 { a &<< n }
/// a shifted right by n modulo 32, zeros coming in.
@inline(never) public func shr32(_ a: UInt32, _ n: UInt32) -> UInt32 { a &>> n }
/// a shifted right by n modulo 32, the sign coming in.
@inline(never) public func sar32(_ a: Int32, _ n: Int32) -> Int32 { a &>> n }
/// a shifted left by n modulo 8, the low byte.
@inline(never) public func shl8(_ a: UInt8, _ n: UInt8) -> UInt8 { a &<< n }
