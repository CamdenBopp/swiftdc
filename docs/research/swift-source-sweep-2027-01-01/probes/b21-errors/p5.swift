// Probe 5: @objc enum errors, the error word on the thrown edge of an unresolved callee, a thrown call result. Own code.
import Foundation

@objc public enum OE: Int, Error { case first = 1, second = 2, third = 0 }
public enum E1: Error { case a, b, c }

@inline(never) public func sink(_ x: Int) { print(x) }
@inline(never) public func tObjc(_ x: Int) throws(OE) -> Int { if x < 0 { throw .first }; if x == 0 { throw .third }; return x }
@inline(never) public func tObjc2(_ x: Int) throws(OE) -> Int { if x < 0 { throw .second }; return x }
@inline(never) public func takeOE(_ e: OE) { print(e.rawValue) }
public func passOE() { takeOE(.second) }
public func whichOE(_ e: OE) -> Int { switch e { case .first: return 10; case .second: return 20; case .third: return 30 } }
public func catchOE(_ x: Int) -> Int { do { return try tObjc(x) } catch { return error == .first ? 100 : 200 } }

@inline(never) public func report(_ e: E1) { print(e) }
public protocol P { func runT(_ x: Int) throws(E1) -> Int }
open class K { public init() {}
    open func run(_ x: Int) throws(E1) -> Int { if x < 0 { throw .a }; return x } }
public func viaPTReport(_ p: any P, _ x: Int) -> Int { do { return try p.runT(x) } catch { report(error); return -1 } }
public func viaClassReport(_ k: K, _ x: Int) -> Int { do { return try k.run(x) } catch { report(error); return -1 } }
public func viaClosureReport(_ x: Int, _ f: (Int) throws(E1) -> Int) -> Int { do { return try f(x) } catch { report(error); return -1 } }
@inline(never) public func t1(_ x: Int) throws(E1) -> Int { if x < 0 { throw .c }; return x &+ 1 }
public func directReport(_ x: Int) -> Int { do { return try t1(x) } catch { report(error); return -1 } }

@inline(never) public func makeErr(_ x: Int) -> any Error { x > 3 ? E1.a : E1.b }
public func throwMade(_ x: Int) throws -> Int { if x < 0 { throw makeErr(x) }; return x }
public final class Store { public var last: any Error = E1.a; public init() {}
    public func rethrowLast(_ x: Int) throws -> Int { if x < 0 { throw last }; return x } }
