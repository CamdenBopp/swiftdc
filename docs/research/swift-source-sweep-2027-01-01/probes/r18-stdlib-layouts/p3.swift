// Probe 3: shapes that stress the array-literal and small-string rules.
public var gInts: [Int] = []
public var gAnyBox: Any = 0
public var gStr: String = ""
public typealias T5 = (Int, Int, Int, Int, Int)
public enum Heading: Int { case north = 1, east = 2, south = 4, west = 8 }
@inline(never) public func sinkInts(_ a: [Int]) { gInts = a }
@inline(never) public func sink<T>(_ a: T) { gAnyBox = a }
@inline(never) public func sinkT5(_ a: [T5]) { gAnyBox = a }
@inline(never) public func sinkHeadings(_ a: [Heading]) { gAnyBox = a }
@inline(never) public func sinkI32(_ a: [Int32]) { gAnyBox = a }
@inline(never) public func sinkU8(_ a: [UInt8]) { gAnyBox = a }
@inline(never) public func sinkD(_ a: [Double]) { gAnyBox = a }
@inline(never) public func sinkNested(_ a: [[Int]]) { gAnyBox = a }
@inline(never) public func sinkStr(_ s: String) { gStr = s }
@inline(never) public func mk(_ x: Int) -> T5 { (x, gInts.count, x, x, x) }
@_silgen_name("ext_two") func extTwo(_ a: UInt64, _ b: UInt64)
@_silgen_name("ext_three") func extThree(_ a: UInt64, _ b: UInt64, _ c: UInt64)

// five 5-word tuples: the first is five word stores, the others are written by mk through sret
public func litTuples(_ x: Int) { sinkT5([(x, 1, 2, 3, 4), mk(1), mk(2), mk(3), mk(4)]) }
// enum elements: .south is tag 2, raw value 4
public func litHeadings() { sinkHeadings([.south, .north, .west]) }
public func litNegative() { sinkI32([-1, 2]) }
public func litNegativeInt() { sinkInts([-5, 2]) }
public func litTrunc(_ x: Int) { sinkU8([UInt8(truncatingIfNeeded: x), 2]) }
public func litDoubles(_ x: Double) { sinkD([x, 2.5]) }
public func litNested(_ x: Int) { sinkNested([[x, 2], [3]]) }
public func litCond(_ c: Bool, _ x: Int, _ y: Int) { sinkInts([c ? x : y, 2]) }
// the literal is changed before it is used
public func litThenSet(_ x: Int) { var a = [x, 2, 3]; a[0] = 9; sinkInts(a) }
public func litThenAppend(_ x: Int) { var a = [x, 2, 3]; a.append(5); sinkInts(a) }
public func litThenSwap(_ x: Int) { var a = [x, 2, 3]; a.swapAt(0, 2); sinkInts(a) }
public func litTwice(_ x: Int) { let a = [x, 2]; sinkInts(a); sinkInts(a) }

// two integers whose bits look like a one-byte small string
public func pairLooksSmall() { extTwo(0x4142434445464748, 0xE100_0000_0000_0000) }
public func pairLooksSmall2() { extTwo(72, 0xE100_0000_0000_0000) }
public func pairMiddle() { extThree(7, 0x6f6c6c6568, 0xE500_0000_0000_0000) }

// a large literal with a NUL inside
public func nulLiteralStore() { gStr = "abc\0defghijklmnopqrstuvwxyz" }
public func nulLiteralArg() { sinkStr("abc\0defghijklmnopqrstuvwxyz") }
public func nulLiteralRet() -> String { "key\0value-with-a-long-tail" }
public func nulLiteralGeneric() { sink("abc\0defghijklmnopqrstuvwxyz") }
public func switchStr(_ s: String) -> Int {
  switch s { case "alpha": return 1; case "a much longer case label": return 2; default: return 0 }
}
public let gTable: [Int] = [5, 6, 7]
public let gNames: [String] = ["x", "a name of more than fifteen bytes"]
public func useTable(_ i: Int) -> Int { gTable[i] }
public func appendOne(_ a: inout [Int], _ x: Int) { a.append(x) }
public func storeElem(_ a: inout [Int], _ x: Int) { a[1] = x }
