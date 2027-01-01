// Probe H: unsigned comparisons against large constants, offset switch subjects. Own code.
@inline(never) public func uBig(_ a: UInt) -> Bool { a > 0xffff_ffff_ffff_fff0 }
@inline(never) public func uBigBr(_ a: UInt) -> Int { if a >= 0xffff_ffff_ffff_0000 { return 1 }; return 2 }
@inline(never) public func uHalf(_ a: UInt) -> Bool { a > 0x9000_0000_0000_0000 }
@inline(never) public func u32Big(_ a: UInt32) -> Bool { a > 0xffff_fff0 }
@inline(never) public func uSub(_ a: UInt, _ b: UInt) -> Bool { a &- b > 0xffff_ffff_ffff_ff00 }
@inline(never) public func udivMixed(_ a: UInt, _ b: Int) -> UInt { a / UInt(bitPattern: b | 1) }
@inline(never) public func sremOnUInts(_ a: UInt, _ b: UInt) -> UInt { UInt(bitPattern: Int(bitPattern: a) % Int(bitPattern: b | 1)) }
@inline(never) public func sshrOnUInt(_ a: UInt) -> UInt { UInt(bitPattern: Int(bitPattern: a) >> 3) }
@inline(never) public func uMax(_ a: UInt, _ b: UInt) -> UInt { max(a, b) }
@inline(never) public func uClamp(_ a: UInt) -> UInt { min(a, 0xffff_ffff_ffff_fff0) }
@inline(never) public func h0(_ x: Int) -> Int { print("h0", x); return 2 }
@inline(never) public func h1(_ x: Int) -> Int { print("h1", x); return 7 }
@inline(never) public func h2(_ x: Int) -> Int { print("h2", x); return 12 }
@inline(never) public func h3(_ x: Int) -> Int { print("h3", x); return 17 }
@inline(never) public func h4(_ x: Int) -> Int { print("h4", x); return 22 }
@inline(never) public func h5(_ x: Int) -> Int { print("h5", x); return 27 }
@inline(never) public func offInt(_ x: Int, _ y: Int) -> Int {
  switch x {
  case 40: return h0(y) &+ 0
  case 41: return h1(y) &+ 1
  case 42: return h2(y) &+ 2
  case 43: return h3(y) &+ 3
  case 44: return h4(y) &+ 4
  case 45: return h5(y) &+ 5
  default: return -1
  }
}
