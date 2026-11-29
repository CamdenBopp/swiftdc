// The same callers as cresultwidth.swift, bound to cresultwidthkit.c
// instead of the C library. This `atoi` is the kit's, and nothing declares
// how wide its result is (it leaves bit 40 set); `result32` has no SDK
// declaration at all. The declarations below are this file's claim, not
// the provider's.
//
// True behaviour: twinForwarded(p) is the low 32 bits of the kit's atoi,
// twinChained(p) is `take32` of those bits, undeclaredForwarded() == -7.
@_silgen_name("atoi") func kitAtoi(_ text: UnsafePointer<CChar>) -> Int32
@_silgen_name("result32") func result32() -> Int32

@inline(never) public func take32(_ v: Int32) -> Int { Int(v) &* 3 }

@inline(never) public func twinForwarded(_ p: UnsafePointer<CChar>) -> Int32 { kitAtoi(p) }
@inline(never) public func twinChained(_ p: UnsafePointer<CChar>) -> Int { take32(kitAtoi(p)) }
@inline(never) public func undeclaredForwarded() -> Int32 { result32() }
@inline(never) public func undeclaredChained() -> Int { take32(result32()) }
