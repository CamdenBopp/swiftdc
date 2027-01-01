// Probe 1: how globals and statics are reached.
@inline(never) public func compute(_ seed: Int) -> Int { return seed &* 31 &+ 7 }

public var gInt = 5                      // statically initialized var
public let gLet = 7                      // statically initialized let
public var gLazy = compute(3)            // lazy: once token + initializer
public let gLazyLet = compute(4)         // lazy let
public var gStr = "a fairly long string literal, not small"
public let gArr = [11, 22, 33]           // array literal: static object at -O
private var pCount = 0                   // private: discriminated name
fileprivate var pLazy = compute(9)
var iTuple = (1, 2)                      // internal tuple

public final class Box { public var v = 3; public init() {} }

public struct S {
    public static var counter = 0        // static stored, statically initialized
    public static let shared = Box()     // static let, lazy (object)
    public static var lazyS = compute(5) // static var, lazy
    static let pair = (compute(1), compute(2))
}
public enum E {
    public static let table: [String: Int] = ["a": 1, "b": 2]
}
public class K {
    public static let inst = K()
    public class var cv: Int { return 1 }
    public static var sv = compute(6)
    var f = 0
}

public func readAll() -> Int {
    return gInt &+ gLet &+ gLazy &+ gLazyLet &+ gArr[1] &+ pCount &+ pLazy &+ iTuple.1
}
public func writeGlobals(_ x: Int) {
    gInt = x
    S.counter = x
    pCount = x
    gLazy = x
    S.lazyS = x
    iTuple.1 = x
}
public func bump() { S.counter += 1; pCount += 2 }
public func useShared() -> Int { return S.shared.v &+ K.inst.f &+ K.sv }
public func readPair() -> Int { return S.pair.0 &+ S.pair.1 }
public func readStr() -> String { return gStr }
public func lookup(_ k: String) -> Int? { return E.table[k] }
public func setTwo() { gInt = 2 }
