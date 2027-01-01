// Probe 8: Error boxes and Optionals of one-pointer existentials.
public struct BigErr: Error { var a: Int, b: Int, c: Int }
public enum E: Error { case a, b(Int) }
public protocol Obj: AnyObject { func poke(_ k: Int) -> Int }
public var g1 = 0
@inline(never) public func sink(_ v: Int) { g1 &+= v }

@inline(never) public func optErr(_ e: (any Error)?, _ k: Int) -> Int { sink(k); return e == nil ? 1 : 0 }
@inline(never) public func optObj(_ o: (any Obj)?, _ k: Int) -> Int { sink(k); return o == nil ? 1 : 0 }
@inline(never) public func optAnyType(_ t: Any.Type?, _ k: Int) -> Int { sink(k); return t == nil ? 1 : 0 }
@inline(never) public func optAnyObject(_ o: AnyObject?, _ k: Int) -> Int { sink(k); return o == nil ? 1 : 0 }
@inline(never) public func retOptErr(_ k: Int) -> (any Error)? { k > 0 ? E.b(k) : nil }
@inline(never) public func callOptErr(_ k: Int) -> Int { optErr(nil, k) &+ optErr(E.a, 7) }

@inline(never) public func rethrow(_ e: any Error, _ k: Int) throws -> Int { if k > 0 { throw e }; return k }
@inline(never) public func wrap(_ k: Int) -> any Error { BigErr(a: k, b: 1, c: 2) }
@inline(never) public func code(_ e: any Error) -> Int { if let b = e as? BigErr { return b.b }; return 0 }
@inline(never) public func errType(_ e: any Error) -> Any.Type { type(of: e) }
@inline(never) public func isE(_ e: any Error) -> Bool { e is E }
@inline(never) public func thrower(_ k: Int) throws -> Int { if k < 0 { throw BigErr(a: k, b: 1, c: 2) }; return k }
@inline(never) public func catchBig(_ k: Int) -> Int { do { return try thrower(k) } catch let e as BigErr { return e.c } catch { return -1 } }
@inline(never) public func resultOf(_ k: Int) -> Result<Int, any Error> { k > 0 ? .success(k) : .failure(E.a) }
