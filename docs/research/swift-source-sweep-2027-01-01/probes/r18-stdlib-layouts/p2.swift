// Probe 2: literals with opaque sinks, and inlined storage accesses.
public var gInts: [Int] = []
public var gStrings: [String] = []
public var gAny: [Any] = []
public var gOpt: [Int?] = []
public var gBytes: [UInt8] = []
public var gPairs: [(Int, Int)] = []
public var gStr: String = ""
public var gOptStr: String? = nil
public var gChar: Character = "a"
public var gTwo: (UInt64, UInt64) = (0, 0)
public var gFives: [Five] = []
public var gDict: [String: Int] = [:]
public final class Node { public var v = 0; public init() {} }
@inline(never) public func sinkInts(_ a: [Int]) { gInts = a }
@inline(never) public func sinkStrings(_ a: [String]) { gStrings = a }
@inline(never) public func sinkAny(_ a: [Any]) { gAny = a }
@inline(never) public func sinkOpt(_ a: [Int?]) { gOpt = a }
@inline(never) public func sinkBytes(_ a: [UInt8]) { gBytes = a }
@inline(never) public func sinkPairs(_ a: [(Int, Int)]) { gPairs = a }
@inline(never) public func sinkStr(_ s: String) { gStr = s }
@inline(never) public func sinkOptStr(_ s: String?) { gOptStr = s }
@inline(never) public func sinkChar(_ c: Character) { gChar = c }
@inline(never) public func sinkTwo(_ a: UInt64, _ b: UInt64) { gTwo = (a, b) }
@inline(never) public func sinkDict(_ d: [String: Int]) { gDict = d }
public struct Five { public var a, b, c, d, e: Int }
@inline(never) public func makeFive(_ x: Int) -> Five { Five(a: x, b: gInts.count, c: x, d: x, e: x) }
@inline(never) public func sinkFives(_ a: [Five]) { gFives = a }

public func litInts(_ x: Int) { sinkInts([x, 2, 3]) }
public func litConstInts() { sinkInts([11, 22, 33]) }
public func litStrings(_ s: String) { sinkStrings(["ab", s]) }
public func litConstStrings() { sinkStrings(["ab", "a string of more than fifteen bytes"]) }
public func litAnyMixed(_ x: Int, _ y: Any) { sinkAny([x, y]) }
public func litAnyTwo(_ x: Int, _ s: String) { sinkAny([x, s]) }
public func litOpt(_ x: Int) { sinkOpt([x, nil]) }
public func litBytes() { sinkBytes([1, 2, 3, 4]) }
public func litBytesVar(_ x: UInt8) { sinkBytes([x, 2, 3, 4]) }
public func litPairs(_ x: Int) { sinkPairs([(x, 1), (2, x)]) }
public func litFives(_ x: Int) { sinkFives([Five(a: x, b: 7, c: 8, d: 9, e: 10), makeFive(1), makeFive(2), makeFive(3), makeFive(4)]) }
public func retInts(_ x: Int) -> [Int] { [x, x + 1] }
public func litDict(_ x: Int) { sinkDict(["one": x, "two": 2]) }

public func strSmall() { sinkStr("abc") }
public func strSmall15() { sinkStr("abcdefghijklmno") }
public func strLarge16() { sinkStr("abcdefghijklmnop") }
public func strSmallNonASCII() { sinkStr("café") }
public func strLargeNonASCII() { sinkStr("naïve café au lait, s'il vous plaît") }
public func strEmpty() { sinkStr("") }
public func strNil() { sinkOptStr(nil) }
public func strSome() { sinkOptStr("xyz") }
public func charLit() { sinkChar("q") }
public func twoInts() { sinkTwo(0x4142434445464748, 0xE100000000000000) }
public func retStr() -> String { "ret-small" }
public func retLarge() -> String { "a large literal returned here" }
public func retOptNil() -> String? { nil }
public func cmpStr(_ s: String) -> Bool { s == "needle" }
public func cmpLarge(_ s: String) -> Bool { s == "a considerably longer needle" }
public func storeGlobalStr() { gStr = "stored-small" }
public func storeGlobalLarge() { gStr = "stored a large literal here" }

// inlined storage accesses
public func countInts(_ a: [Int]) -> Int { a.count }
public func emptyInts(_ a: [Int]) -> Bool { a.isEmpty }
public func indexInts(_ a: [Int], _ i: Int) -> Int { a[i] }
public func firstInts(_ a: [Int]) -> Int? { a.first }
public func capInts(_ a: [Int]) -> Int { a.capacity }
public func countNodes(_ a: [Node]) -> Int { a.count }
public func indexNodes(_ a: [Node], _ i: Int) -> Node { a[i] }
public func countContig(_ a: ContiguousArray<Int>) -> Int { a.count }
public func indexStrings(_ a: [String], _ i: Int) -> String { a[i] }
public func strIsEmpty(_ s: String) -> Bool { s.isEmpty }
public func strUTF8Count(_ s: String) -> Int { s.utf8.count }
public func optStrIsNil(_ s: String?) -> Bool { s == nil }
public func dictCount(_ d: [String: Int]) -> Int { d.count }
public func dictEmpty(_ d: [String: Int]) -> Bool { d.isEmpty }
public func dictNodeCount(_ d: [ObjectIdentifier: Node]) -> Int { d.count }
public func setCount(_ s: Set<Int>) -> Int { s.count }
public func sumInts(_ a: [Int]) -> Int { var t = 0; for x in a { t &+= x }; return t }
public struct Holder { public var items: [Int]; public var name: String
  public func n() -> Int { items.count }
  public func emptyName() -> Bool { name.isEmpty }
}
public final class Box { public var items: [Int] = []; public var name = ""
  public init() {}
  public func n() -> Int { items.count }
  public func third() -> Int { items[2] }
  public func emptyName() -> Bool { name.isEmpty }
  public func setName() { name = "" }
  public func setName2() { name = "fresh" }
}
