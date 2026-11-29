// A C function's result has the width its declaration gives it. `int
// atoi(const char *)` defines the low 32 bits of x0 and nothing above
// them, so a caller that wants an Int widens it (`sxtw`), and one that
// wants an Int32 hands x0 on as it is. `long atol` defines all 64.
//
// True behaviour, with p pointing at the digits of n:
//   forwarded(p)        == Int32(n)            x0 handed on (`b atoi` at -O)
//   chained(p)          == abs(Int32(n))       atoi's x0 is abs's w0
//   handedToSwift(p)    == 3 * n               atoi's x0 is take32's Int32
//   widened(p)          == n                   sxtw x0, w0
//   reinterpreted(p)    == UInt32(bitPattern: Int32(n))
//   unsignedForwarded(n) is arc4random_uniform(n), a UInt32, handed on
//   truncatedLong(p)    == the low 32 bits of atol(p): a long is not an int
//   truncatedLongArgument(p) == abs of those low 32 bits
//   enumRaw()           == qos_class_self().rawValue: an enum's width is
//                          not in the table, and optimized this is `b
//                          qos_class_self`
import Darwin

@inline(never) public func take32(_ v: Int32) -> Int { Int(v) &* 3 }

@inline(never) public func forwarded(_ p: UnsafePointer<CChar>) -> Int32 { atoi(p) }
@inline(never) public func chained(_ p: UnsafePointer<CChar>) -> Int32 { abs(atoi(p)) }
@inline(never) public func handedToSwift(_ p: UnsafePointer<CChar>) -> Int { take32(atoi(p)) }
@inline(never) public func widened(_ p: UnsafePointer<CChar>) -> Int { Int(atoi(p)) }
@inline(never) public func reinterpreted(_ p: UnsafePointer<CChar>) -> UInt32 { UInt32(bitPattern: atoi(p)) }
@inline(never) public func unsignedForwarded(_ n: UInt32) -> UInt32 { arc4random_uniform(n) }
@inline(never) public func truncatedLong(_ p: UnsafePointer<CChar>) -> Int32 { Int32(truncatingIfNeeded: atol(p)) }
@inline(never) public func truncatedLongArgument(_ p: UnsafePointer<CChar>) -> Int32 {
    abs(Int32(truncatingIfNeeded: atol(p)))
}
@inline(never) public func enumRaw() -> UInt32 { qos_class_self().rawValue }
