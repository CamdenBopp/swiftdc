// Probe 3: typed-error result classification, typed try!, inferred no-return. Own code.
public enum E1: Error { case a, b, c }
public protocol P { func f() -> Int }
public struct S4 { public var a, b, c, d: Int }
public struct G<T> { public var t: T
    @inline(never) public func m(_ x: Int) throws(E1) -> Int { if x < 0 { throw .b }; return x }
    @inline(never) public func arr(_ x: Int) throws(E1) -> [T] { if x < 0 { throw .c }; return [t] }
}
@inline(never) public func sink(_ x: Int) { print(x) }
@inline(never) public func t1(_ x: Int) throws(E1) -> Int { if x < 0 { throw .c }; return x &+ 1 }

@inline(never) public func tAny(_ x: Int) throws(E1) -> Any { if x < 0 { throw .b }; return x }
@inline(never) public func tExist(_ x: Int, _ p: any P) throws(E1) -> any P { if x < 0 { throw .c }; return p }
@inline(never) public func tOpt(_ x: Int) throws(E1) -> Int? { if x < 0 { throw .b }; return x == 0 ? nil : x }
@inline(never) public func tTuple4(_ x: Int) throws(E1) -> (Int, Int, Int, Int) { if x < 0 { throw .c }; return (x, 1, 2, 3) }
@inline(never) public func tTuple5(_ x: Int) throws(E1) -> (Int, Int, Int, Int, Int) { if x < 0 { throw .b }; return (x, 1, 2, 3, 4) }
@inline(never) public func tS4(_ x: Int) throws(E1) -> S4 { if x < 0 { throw .c }; return S4(a: x, b: 1, c: 2, d: 3) }
@inline(never) public func tSub(_ x: Int, _ s: Substring) throws(E1) -> Substring { if x < 0 { throw .b }; return s }
@inline(never) public func tFloatPair(_ x: Int) throws(E1) -> (Float, Int) { if x < 0 { throw .c }; return (1.5, x) }
@inline(never) public func tObj(_ x: Int, _ o: AnyObject) throws(E1) -> AnyObject { if x < 0 { throw .b }; return o }
@inline(never) public func tFn(_ x: Int) throws(E1) -> (Int) -> Int { if x < 0 { throw .c }; return { $0 &+ x } }
@inline(never) public func tMeta(_ x: Int) throws(E1) -> Any.Type { if x < 0 { throw .b }; return Int.self }
@inline(never) public func tOptAny(_ x: Int) throws(E1) -> Any? { if x < 0 { throw .c }; return nil }
@inline(never) public func tMixed(_ x: Int) throws(E1) -> (Double, Double, Double, Double, Int) { if x < 0 { throw .b }; return (1, 2, 3, 4, x) }

// forced try on a typed call
public func forceTyped(_ x: Int) -> Int { try! t1(x) }
public func forceTypedThenWork(_ x: Int) -> Int { let v = try! t1(x); sink(v); return v &* 2 }
// a function that returns () by its signature and never returns
@inline(never) public func die(_ e: any Error) { fatalError("dead \(e)") }
@inline(never) public func u1(_ x: Int) throws -> Int { if x < 0 { throw E1.b }; return x &+ 1 }
public func catchDie(_ x: Int) -> Int { do { return try u1(x) } catch { die(error) }; return 0 }
public func catchDieMore(_ x: Int, _ y: Int) -> Int {
    if y == 3 { do { sink(try u1(x)) } catch { die(error) } }
    sink(y); return y &+ 1
}

// associated error type through a witness
public protocol Q { associatedtype F: Error; func go(_ x: Int) throws(F) -> Int }
public struct QS: Q { public var k: Int
    public func go(_ x: Int) throws(E1) -> Int { if x == k { throw .c }; return x } }
@inline(never) public func viaQ<T: Q>(_ t: T, _ x: Int) -> Int { do { return try t.go(x) } catch { return -1 } }
public func useQ(_ x: Int) -> Int { viaQ(QS(k: 4), x) }
