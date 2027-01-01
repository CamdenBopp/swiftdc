// Probe 4: reabstraction thunks of throwing function values. Own code.
public enum E1: Error { case a, b, c }
@inline(never) public func sink(_ x: Int) { print(x) }
@inline(never) public func u1(_ x: Int) throws -> Int { if x < 0 { throw E1.b }; return x &+ 1 }
@inline(never) public func t1(_ x: Int) throws(E1) -> Int { if x < 0 { throw .c }; return x &+ 1 }

@inline(never) public func gmap<T, U>(_ v: T, _ f: (T) throws -> U) rethrows -> U { try f(v) }
@inline(never) public func gmapT<T, U, E: Error>(_ v: T, _ f: (T) throws(E) -> U) throws(E) -> U { try f(v) }

public func useGmap(_ x: Int, _ f: (Int) throws -> Int) throws -> Int { try gmap(x, f) &+ 1 }
public func useGmapCatch(_ x: Int, _ f: (Int) throws -> Int) -> Int { do { return try gmap(x, f) } catch { return -1 } }
public func useGmapT(_ x: Int, _ f: (Int) throws(E1) -> Int) throws(E1) -> Int { try gmapT(x, f) &+ 1 }
public func useGmapFn(_ x: Int) -> Int { do { return try gmap(x, u1) } catch { return -2 } }

// a stored throwing function value, and the same re-abstracted into Any
public struct Holder { public var f: (Int) throws -> Int
    public func call(_ x: Int) -> Int { do { return try f(x) } catch { return -3 } } }
public func boxIt(_ f: @escaping (Int) throws -> Int) -> Any { f }
public func unboxIt(_ a: Any, _ x: Int) -> Int {
    guard let f = a as? (Int) throws -> Int else { return -4 }
    do { return try f(x) } catch { return -5 }
}
// nested handlers in a throwing function
public func nested(_ x: Int) throws -> Int {
    do { do { return try u1(x) } catch E1.a { return try u1(x &+ 1) } } catch E1.b { return 7 }
}
// an ignored error, then another throwing call
public func ignoreThenTry(_ x: Int) throws -> Int {
    let a = (try? u1(x)) ?? 0
    return try u1(a &- 5) &+ a
}
