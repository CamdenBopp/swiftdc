// Probe 1: array literal recovery and string literal words.
@inline(never) public func sinkInts(_ a: [Int]) {}
@inline(never) public func sinkStrings(_ a: [String]) {}
@inline(never) public func sinkAny(_ a: [Any]) {}
@inline(never) public func sinkOpt(_ a: [Int?]) {}
@inline(never) public func sinkBytes(_ a: [UInt8]) {}
@inline(never) public func sinkPairs(_ a: [(Int, Int)]) {}
@inline(never) public func sinkStr(_ s: String) {}
@inline(never) public func sinkOptStr(_ s: String?) {}
@inline(never) public func sinkChar(_ c: Character) {}
@inline(never) public func sinkTwo(_ a: UInt64, _ b: UInt64) {}
@inline(never) public func sinkGeneric<T>(_ t: T) {}
public struct Five { public var a, b, c, d, e: Int }
@inline(never) public func makeFive(_ x: Int) -> Five { Five(a: x, b: x, c: x, d: x, e: x) }
@inline(never) public func sinkFives(_ a: [Five]) {}

public func litInts(_ x: Int) { sinkInts([x, 2, 3]) }
public func litConstInts() { sinkInts([11, 22, 33]) }
public func litStrings(_ s: String) { sinkStrings(["ab", s]) }
public func litAnyMixed(_ x: Int, _ y: Any) { sinkAny([x, y]) }
public func litAnyTwo(_ x: Int, _ s: String) { sinkAny([x, s]) }
public func litOpt(_ x: Int) { sinkOpt([x, nil]) }
public func litBytes() { sinkBytes([1, 2, 3, 4]) }
public func litPairs(_ x: Int) { sinkPairs([(x, 1), (2, x)]) }
// five 5-word elements: the first written by stores, the rest by sret calls
public func litFives(_ x: Int) { sinkFives([Five(a: x, b: 7, c: 8, d: 9, e: 10), makeFive(1), makeFive(2), makeFive(3), makeFive(4)]) }
public func retInts(_ x: Int) -> [Int] { [x, x + 1] }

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
public func genericStr() { sinkGeneric("hello") }
public func retStr() -> String { "ret-small" }
public func retLarge() -> String { "a large literal returned here" }
public func cmpStr(_ s: String) -> Bool { s == "needle" }
public func cmpLarge(_ s: String) -> Bool { s == "a considerably longer needle" }
