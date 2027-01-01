// Probe B: conversions, signedness of division and comparison, float conversions. Own code.
@inline(never) public func toI8(_ a: Int) -> Int8 { Int8(a) }
@inline(never) public func toU8(_ a: Int) -> UInt8 { UInt8(a) }
@inline(never) public func toU(_ a: Int) -> UInt { UInt(a) }
@inline(never) public func toI(_ a: UInt) -> Int { Int(a) }
@inline(never) public func toI32(_ a: Int) -> Int32 { Int32(a) }
@inline(never) public func toU32(_ a: Int) -> UInt32 { UInt32(a) }
@inline(never) public func u32toI8(_ a: UInt32) -> Int8 { Int8(a) }
@inline(never) public func exactI8(_ a: Int) -> Int8? { Int8(exactly: a) }
@inline(never) public func exactU(_ a: Int) -> UInt? { UInt(exactly: a) }
@inline(never) public func truncI8(_ a: Int) -> Int8 { Int8(truncatingIfNeeded: a) }
@inline(never) public func clampU8(_ a: Int) -> UInt8 { UInt8(clamping: a) }
@inline(never) public func dToI(_ d: Double) -> Int { Int(d) }
@inline(never) public func dToU(_ d: Double) -> UInt { UInt(d) }
@inline(never) public func fToI32(_ f: Float) -> Int32 { Int32(f) }
@inline(never) public func dExact(_ d: Double) -> Int? { Int(exactly: d) }
@inline(never) public func dToU8(_ d: Double) -> UInt8 { UInt8(d) }
// signedness that differs from the declared parameter types
@inline(never) public func udivOnInts(_ a: Int, _ b: Int) -> Int { Int(bitPattern: UInt(bitPattern: a) / UInt(bitPattern: b | 1)) }
@inline(never) public func uremOnInts(_ a: Int, _ b: Int) -> Int { Int(bitPattern: UInt(bitPattern: a) % UInt(bitPattern: b | 1)) }
@inline(never) public func sdivOnUInts(_ a: UInt, _ b: UInt) -> UInt { UInt(bitPattern: Int(bitPattern: a) / Int(bitPattern: b | 1)) }
@inline(never) public func ucmpOnInts(_ a: Int, _ b: Int) -> Bool { UInt(bitPattern: a) < UInt(bitPattern: b) }
@inline(never) public func scmpOnUInts(_ a: UInt, _ b: UInt) -> Bool { Int(bitPattern: a) < Int(bitPattern: b) }
@inline(never) public func ucmpBranch(_ a: UInt, _ b: UInt) -> Int { if a &- b > 100 { return 1 }; return 2 }
@inline(never) public func sdivK(_ a: UInt) -> UInt { UInt(bitPattern: Int(bitPattern: a) / 7) }
@inline(never) public func udivK(_ a: Int) -> Int { Int(bitPattern: UInt(bitPattern: a) / 7) }
@inline(never) public func udivK2(_ a: UInt) -> UInt { a / 7 }
@inline(never) public func minU(_ a: UInt, _ b: UInt) -> UInt { a < b ? a : b }
@inline(never) public func minI(_ a: Int, _ b: Int) -> Int { a < b ? a : b }
@inline(never) public func fcmpLt(_ a: Double, _ b: Double) -> Int { if a < b { return 1 }; return 2 }
@inline(never) public func fcmpNotLt(_ a: Double, _ b: Double) -> Int { if !(a < b) { return 1 }; return 2 }
@inline(never) public func fcmpGe(_ a: Double, _ b: Double) -> Int { if a >= b { return 1 }; return 2 }
@inline(never) public func fcmpLe(_ a: Double, _ b: Double) -> Bool { a <= b }
@inline(never) public func fcmpNotLe(_ a: Double, _ b: Double) -> Bool { !(a <= b) }
@inline(never) public func fcmpNe(_ a: Double, _ b: Double) -> Bool { a != b }
@inline(never) public func fcmpRange(_ a: Double) -> Bool { a > 1.5 && a < 9.5 }
@inline(never) public func fsel(_ a: Double, _ b: Double) -> Double { a < b ? a : b }
@inline(never) public func isNaN(_ a: Double) -> Bool { a.isNaN }
@inline(never) public func i32cmp(_ a: Int32, _ b: Int32) -> Bool { a < b }
@inline(never) public func u8cmp(_ a: UInt8, _ b: UInt8) -> Bool { a < b }
@inline(never) public func i8cmp(_ a: Int8, _ b: Int8) -> Int { if a < b { return 1 }; return 2 }
@inline(never) public func rangeChk(_ a: Int) -> Bool { (3..<10).contains(a) }
@inline(never) public func rangeChk2(_ a: Int, _ lo: Int, _ hi: Int) -> Bool { a >= lo && a < hi }
