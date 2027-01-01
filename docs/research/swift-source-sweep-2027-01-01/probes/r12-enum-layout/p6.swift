import Foundation
// A non-frozen enum of a resilient library: the tag index is loaded from the
// library's exported `enum case for …` global (GenEnum.cpp loadResilientTagIndex)
// and compared with the getEnumTag witness's result.
@inline(never) public func isDay(_ c: Calendar.Component) -> Bool { if case .day = c { return true }; return false }
@inline(never) public func makeDay() -> Calendar.Component { .day }
@inline(never) public func kind(_ c: Calendar.Component) -> Int {
    switch c { case .year: return 1; case .month: return 2; case .hour: return 3; default: return 0 }
}
public final class C { public init() {} }
@inline(never) public func a0() { print(0) }
@inline(never) public func a1() { print(1) }
@inline(never) public func a2() { print(2) }
@inline(never) public func a3() { print(3) }
@inline(never) public func a4() { print(4) }
@inline(never) public func a5() { print(5) }
public enum Op { case a, b, c, d, e, f, g, h }
@inline(never) public func run(_ o: Op) {      // jump table over tags 2...7 after a range check
    switch o {
    case .a, .b: break
    case .c: a0()
    case .d: a1()
    case .e: a2()
    case .f: a3()
    case .g: a4()
    case .h: a5()
    }
}
@inline(never) public func optC(_ c: C?) -> Bool { c == nil }
@inline(never) public func optCMake() -> C? { nil }
public enum Suit: String { case hearts, spades, clubs }
@inline(never) public func suitIsClubs(_ s: Suit) -> Bool { s == .clubs }
@inline(never) public func suitRaw(_ s: Suit) -> String { s.rawValue }
