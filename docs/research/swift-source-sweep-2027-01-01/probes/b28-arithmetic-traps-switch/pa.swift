// Probe A: checked arithmetic, division, shifts. Own code, written for this review.
@inline(never) public func addI(_ a: Int, _ b: Int) -> Int { a + b }
@inline(never) public func subU(_ a: UInt, _ b: UInt) -> UInt { a - b }
@inline(never) public func addU(_ a: UInt, _ b: UInt) -> UInt { a + b }
@inline(never) public func mulI(_ a: Int, _ b: Int) -> Int { a * b }
@inline(never) public func mulU(_ a: UInt, _ b: UInt) -> UInt { a * b }
@inline(never) public func mulI32(_ a: Int32, _ b: Int32) -> Int32 { a * b }
@inline(never) public func addI32(_ a: Int32, _ b: Int32) -> Int32 { a + b }
@inline(never) public func addU32(_ a: UInt32, _ b: UInt32) -> UInt32 { a + b }
@inline(never) public func subU32(_ a: UInt32, _ b: UInt32) -> UInt32 { a - b }
@inline(never) public func addI8(_ a: Int8, _ b: Int8) -> Int8 { a + b }
@inline(never) public func addU8(_ a: UInt8, _ b: UInt8) -> UInt8 { a + b }
@inline(never) public func subU8(_ a: UInt8, _ b: UInt8) -> UInt8 { a - b }
@inline(never) public func addU16(_ a: UInt16, _ b: UInt16) -> UInt16 { a + b }
@inline(never) public func mulU8(_ a: UInt8, _ b: UInt8) -> UInt8 { a * b }
@inline(never) public func negI(_ a: Int) -> Int { -a }
@inline(never) public func absI(_ a: Int) -> Int { abs(a) }
@inline(never) public func divI(_ a: Int, _ b: Int) -> Int { a / b }
@inline(never) public func remI(_ a: Int, _ b: Int) -> Int { a % b }
@inline(never) public func divU(_ a: UInt, _ b: UInt) -> UInt { a / b }
@inline(never) public func remU(_ a: UInt, _ b: UInt) -> UInt { a % b }
@inline(never) public func divI32(_ a: Int32, _ b: Int32) -> Int32 { a / b }
@inline(never) public func divK(_ a: Int) -> Int { a / 7 }
@inline(never) public func remK(_ a: Int) -> Int { a % 8 }
@inline(never) public func shlI(_ a: Int, _ n: Int) -> Int { a << n }
@inline(never) public func shrI(_ a: Int, _ n: Int) -> Int { a >> n }
@inline(never) public func shrU(_ a: UInt, _ n: Int) -> UInt { a >> n }
@inline(never) public func shlMask(_ a: Int, _ n: Int) -> Int { a &<< n }
@inline(never) public func shrMask32(_ a: Int32, _ n: Int32) -> Int32 { a &>> n }
@inline(never) public func shlI32(_ a: Int32, _ n: Int32) -> Int32 { a << n }
@inline(never) public func wrapAdd(_ a: Int, _ b: Int) -> Int { a &+ b }
@inline(never) public func ovfAdd(_ a: Int, _ b: Int) -> Bool { a.addingReportingOverflow(b).overflow }
@inline(never) public func ovfMul(_ a: Int, _ b: Int) -> Int { let r = a.multipliedReportingOverflow(by: b); return r.overflow ? -1 : r.partialValue }
@inline(never) public func addThenCmp(_ a: UInt, _ b: UInt) -> Bool { let (s, o) = a.addingReportingOverflow(b); return o || s > 100 }
@inline(never) public func accum(_ xs: [Int]) -> Int { var s = 0; for x in xs { s += x * 3 }; return s }
@inline(never) public func incU(_ a: UInt) -> UInt { a + 1 }
@inline(never) public func decU(_ a: UInt) -> UInt { a - 1 }
@inline(never) public func decI(_ a: Int) -> Int { a - 1 }
@inline(never) public func add3(_ a: Int, _ b: Int, _ c: Int) -> Int { a + b + c }
@inline(never) public func mulK(_ a: Int) -> Int { a * 10 }
@inline(never) public func mulK32(_ a: Int32) -> Int32 { a * 10 }
