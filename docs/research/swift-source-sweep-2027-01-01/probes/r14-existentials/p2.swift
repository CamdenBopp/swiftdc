// Probe 2: call sites that pass existentials, structs holding existentials, Error boxes.
public protocol Shape { func area(_ k: Int) -> Int }
public protocol Obj: AnyObject { func poke(_ k: Int) -> Int }
public final class Ob: Obj { public var w: Int = 3; public init() {}; public func poke(_ k: Int) -> Int { w &+ k } }
public struct Sq: Shape { var n: Int; public func area(_ k: Int) -> Int { n &* k } }
public enum E: Error { case a, b(Int) }
public struct BigErr: Error { var a: Int, b: Int, c: Int }

@inline(never) public func takeOpaque(_ s: any Shape, _ k: Int) -> Int { s.area(k) }
@inline(never) public func takeClass(_ o: any Obj, _ k: Int) -> Int { o.poke(k) }
@inline(never) public func takeAnyObject(_ o: AnyObject, _ k: Int) -> Int { k &+ 1 }
@inline(never) public func takeAny(_ a: Any, _ k: Int) -> Int { k &+ 2 }
@inline(never) public func takeMeta(_ t: any Shape.Type, _ k: Int) -> Int { k &+ 3 }
@inline(never) public func takeAnyMeta(_ t: Any.Type, _ k: Int) -> Int { k &+ 4 }
@inline(never) public func takeErr(_ e: any Error, _ k: Int) -> Int { k &+ 5 }
@inline(never) public func takeOptClass(_ o: (any Obj)?, _ k: Int) -> Int { k &+ 6 }
@inline(never) public func takeAnyClass(_ c: AnyClass, _ k: Int) -> Int { k &+ 7 }

// Callers
@inline(never) public func callOpaque(_ k: Int) -> Int { takeOpaque(Sq(n: k), 11) }
@inline(never) public func callClass(_ o: Ob, _ k: Int) -> Int { takeClass(o, 22) }
@inline(never) public func callAnyObject(_ o: Ob, _ k: Int) -> Int { takeAnyObject(o, 33) }
@inline(never) public func callAny(_ k: Int) -> Int { takeAny(k, 44) }
@inline(never) public func callMeta(_ k: Int) -> Int { takeMeta(Sq.self, 55) }
@inline(never) public func callAnyMeta(_ k: Int) -> Int { takeAnyMeta(Sq.self, 66) }
@inline(never) public func callErr(_ k: Int) -> Int { takeErr(E.b(k), 77) }
@inline(never) public func callOptClass(_ o: Ob, _ k: Int) -> Int { takeOptClass(o, 88) }
@inline(never) public func callAnyClass(_ k: Int) -> Int { takeAnyClass(Ob.self, 99) }
@inline(never) public func forward(_ o: any Obj, _ k: Int) -> Int { takeClass(o, k &+ 1) }
@inline(never) public func forwardOpaque(_ s: any Shape, _ k: Int) -> Int { takeOpaque(s, k &+ 1) }

// Structs that hold existentials
public struct HoldObj { var o: any Obj; var k: Int }
public struct HoldAnyObject { var o: AnyObject; var k: Int }
public struct HoldErr { var e: any Error; var k: Int }
public struct HoldWeak { weak var o: AnyObject?; var k: Int }
public struct HoldUnowned { unowned var o: Ob; var k: Int }
public struct HoldUnownedEx { unowned var o: any Obj; var k: Int }
public struct HoldAny { var a: Any; var k: Int }
public struct HoldMeta { var t: any Shape.Type; var k: Int }
@inline(never) public func useHoldObj(_ h: HoldObj, _ j: Int) -> Int { h.k &+ j }
@inline(never) public func useHoldAnyObject(_ h: HoldAnyObject, _ j: Int) -> Int { h.k &- j }
@inline(never) public func useHoldErr(_ h: HoldErr, _ j: Int) -> Int { h.k &- j }
@inline(never) public func useHoldWeak(_ h: HoldWeak, _ j: Int) -> Int { h.k &- j }
@inline(never) public func useHoldUnowned(_ h: HoldUnowned, _ j: Int) -> Int { h.k &- j }
@inline(never) public func useHoldUnownedEx(_ h: HoldUnownedEx, _ j: Int) -> Int { h.k &- j }
@inline(never) public func useHoldAny(_ h: HoldAny, _ j: Int) -> Int { h.k &- j }
@inline(never) public func useHoldMeta(_ h: HoldMeta, _ j: Int) -> Int { h.k &- j }
extension HoldObj { @inline(never) public func m(_ j: Int) -> Int { k &- j } }
extension HoldWeak { @inline(never) public func m(_ j: Int) -> Int { k &- j } }
extension HoldUnownedEx { @inline(never) public func m(_ j: Int) -> Int { k &- j } }
extension HoldAnyObject { @inline(never) public func m(_ j: Int) -> Int { k &- j } }

// Error boxes
@inline(never) public func thrower(_ k: Int) throws -> Int { if k < 0 { throw E.b(k) }; return k }
@inline(never) public func throwBig(_ k: Int) throws -> Int { if k < 0 { throw BigErr(a: k, b: 1, c: 2) }; return k }
@inline(never) public func catcher(_ k: Int) -> Int { do { return try thrower(k) } catch let e as E { if case .b(let v) = e { return v }; return 0 } catch { return -1 } }
@inline(never) public func errCode(_ e: any Error) -> Int { (e as? BigErr)?.b ?? -2 }
@inline(never) public func errDesc(_ e: any Error) -> Int { e._code }
@inline(never) public func dynType(_ a: Any) -> Any.Type { type(of: a) }
@inline(never) public func dynTypeS(_ s: any Shape) -> any Shape.Type { type(of: s) }
@inline(never) public func dynTypeO(_ o: any Obj) -> any Obj.Type { type(of: o) }
