// Stress the static class layout against the image's own field offset globals.
public protocol Pr { func p() }
public protocol CPr: AnyObject { func c() }
public struct Empty {}
public struct Pair { var a: Int8; var b: Int32 }
public enum Two { case x, y }
public enum Many { case a(Int), b(String), c }
public indirect enum Tree { case leaf, node(Tree, Tree) }
public enum OnePayload { case some(Ref), none1, none2, none3 }
public final class Ref { public init() {} }
public struct G<T> { var t: T; var flag: Bool }
public class Zoo {
    var f00: Bool = false
    var f01: Two? = nil
    var f02: Int8 = 0
    var f03: Empty = Empty()
    var f04: Pair = Pair(a: 1, b: 2)
    var f05: Bool? = nil
    var f06: Int? = nil
    var f07: Bool = true
    var f08: Many = .c
    var f09: Bool = true
    var f10: Tree = .leaf
    var f11: OnePayload = .none1
    var f12: OnePayload? = nil
    var f13: Bool = false
    weak var f14: Ref? = nil
    unowned var f15: Ref
    unowned(unsafe) var f16: Ref
    var f17: Bool = false
    var f18: any Pr
    var f19: (any CPr)? = nil
    var f20: Bool = false
    var f21: () -> Void = {}
    var f22: (() -> Void)? = nil
    var f23: (Int8, Int64, Bool) = (1, 2, true)
    var f24: Bool = false
    var f25: G<Int8> = G(t: 1, flag: true)
    var f26: G<G<Int16>>? = nil
    var f27: Bool = false
    var f28: String? = nil
    var f29: [Int]? = nil
    var f30: Character = "a"
    var f31: Bool = false
    var f32: Ref.Type = Ref.self
    var f33: Any.Type? = nil
    var f34: Double? = nil
    var f35: Float? = nil
    var f36: Bool = false
    var f37: Result<Int8, Never> = .success(1)
    var f38: Substring = ""
    var f39: Bool = false
    var f40: UnsafeMutableRawPointer? = nil
    var f41: Many? = nil
    var f42: Many?? = nil
    var f43: Bool = false
    var f44: Any = 1
    var f45: AnyObject? = nil
    var f46: Bool?? = nil
    var f47: Int16 = 0
    var f48: Optional<(Int8, Bool)> = nil
    var f49: Bool = false
    lazy var f50: Int = 5
    var f51: Bool = false
    var f52: Two = .x
    var f53: (Two, Two?, Bool?) = (.x, nil, nil)
    var f54: Int8 = 0
    public init(r: Ref, p: any Pr) { f15 = r; f16 = r; f18 = p }
}
public class ZooKid: Zoo {
    var k0: Bool = false
    var k1: Int16 = 0
    var k2: Ref? = nil
}
