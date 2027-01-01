// Probe 4: the count-equality rule, the untyped small-string pair, typed elements, Character and Substring.
public var gAnyBox: Any = 0
public var gTwo: (UInt64, UInt64) = (0, 0)
public var gThree: (UInt64, UInt64, UInt64) = (0, 0, 0)
public var gInt = 0
public struct Five {
  public var a, b, c, d, e: Int
  @_transparent public init(a: Int, b: Int, c: Int, d: Int, e: Int) { self.a = a; self.b = b; self.c = c; self.d = d; self.e = e }
}
@inline(never) public func makeFive(_ x: Int) -> Five { Five(a: x, b: gInt, c: x, d: x, e: x) }
@inline(never) public func sinkFives(_ a: [Five]) { gAnyBox = a }
@inline(never) public func sinkI8(_ a: [Int8]) { gAnyBox = a }
@inline(never) public func sinkBools(_ a: [Bool]) { gAnyBox = a }
@inline(never) public func sinkFloats(_ a: [Float]) { gAnyBox = a }
@inline(never) public func sinkCharInt(_ c: Character, _ n: Int) { gAnyBox = c; gInt = n }
@inline(never) public func sinkSubInt(_ s: Substring, _ n: Int) { gAnyBox = s; gInt = n }
@inline(never) public func sinkOptStrInt(_ s: String?, _ n: Int) { gAnyBox = s as Any; gInt = n }
// in-image callees with no Swift signature
@_silgen_name("local_two") @inline(never) public func localTwo(_ a: UInt64, _ b: UInt64) { gTwo = (a, b) }
@_silgen_name("local_three") @inline(never) public func localThree(_ a: UInt64, _ b: UInt64, _ c: UInt64) { gThree = (a, b, c) }

// five 5-word structs: the first is five word stores (its init is transparent), the rest are copied in
public func litFives(_ x: Int) { sinkFives([Five(a: x, b: 7, c: 8, d: 9, e: 10), makeFive(1), makeFive(2), makeFive(3), makeFive(4)]) }
public func litI8(_ x: Int8) { sinkI8([-1, x]) }
public func litBools(_ b: Bool) { sinkBools([true, b, false]) }
public func litFloats(_ f: Float) { sinkFloats([f, 1.5]) }
public func charAndInt() { sinkCharInt("q", 7) }
public func subAndInt(_ s: Substring) { sinkSubInt(s, 7) }
public func nilAndInt() { sinkOptStrInt(nil, 7) }

// two integers, not a String: 0x4142434445464748 and 0xE1 << 56
public func pairLooksSmall() { localTwo(0x4142434445464748, 0xE100_0000_0000_0000) }
public func pairLooksSmall2() { localTwo(72, 0xE100_0000_0000_0000) }
// three integers: 7, 0x6f6c6c6568, 0xE5 << 56
public func tripleLooksSmall() { localThree(7, 0x6f6c6c6568, 0xE500_0000_0000_0000) }
// three integers whose first two look like a string and whose third does not
public func tripleLooksSmall2() { localThree(0x6f6c6c6568, 0xE500_0000_0000_0000, 9) }
