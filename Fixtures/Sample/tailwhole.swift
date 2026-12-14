// A function that ends in a tail call returns what its callee leaves in
// x0 when its own result is one whole register and the callee declares
// the same kind of value under another type name.
//
// At -O each function below is a few moves and one `b`.
//
//   widen       `-> Int64` ending in `b scale`, an `Int`: the same kind
//               of value under another name. `return scale(arg0, 3)`.
//   viaC        `-> Int` ending in `b ext_value`, a C symbol that
//               declares nothing: it may as well never return. The
//               call alone.
//   made        `-> Node` ending in a branch to `fail`, which is
//               `-> Never`. The call alone.
//   asUnsigned  `-> UInt` ending in `b scale`: the bits are scale's, the
//               value is reinterpreted. The call alone.
//   flag        `-> Bool` ending in `b ext_flag`: one bit of the
//               register. The call alone.
//   relay       `-> ()` ending in `b ext_note`. The call alone.
@_silgen_name("ext_value") func extValue(_ x: Int) -> Int
@_silgen_name("ext_flag") func extFlag(_ x: Int) -> Bool
@_silgen_name("ext_note") func extNote(_ x: Int)

@inline(never) public func scale(_ x: Int, _ k: Int) -> Int { (x &* k) ^ (k &+ 0x5a5a) }

@inline(never) public func widen(_ x: Int) -> Int64 { Int64(scale(x, 3)) }
@inline(never) public func viaC(_ x: Int) -> Int { extValue(x &+ 1) }
@inline(never) public func asUnsigned(_ x: Int) -> UInt { UInt(bitPattern: scale(x, 5)) }
@inline(never) public func flag(_ x: Int) -> Bool { extFlag(x &+ 2) }
public final class Node { public var word = 0; public init() {} }
@inline(never) public func fail(_ x: Int) -> Never { extNote(x); fatalError() }
@inline(never) public func made(_ x: Int) -> Node { fail(x &+ 6) }
@inline(never) public func relay(_ x: Int) { extNote(x &+ 4) }
