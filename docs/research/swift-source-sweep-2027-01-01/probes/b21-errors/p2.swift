// Probe 2: error-handling shapes, second set. Own code, written for this review.
import Foundation

public enum E1: Error { case a, b, c }
public enum ER: Int, Error { case low = 5, mid = 90, high = 700 }
public enum EOne: Error { case only }
public struct Code: Error { public var raw: Int }
public struct ES: Error { public var x: Int; public var y: Int }

@inline(never) public func sink(_ x: Int) { print(x) }
@inline(never) public func u1(_ x: Int) throws -> Int { if x < 0 { throw E1.b }; return x &+ 1 }
@inline(never) public func t1(_ x: Int) throws(E1) -> Int { if x < 0 { throw .c }; return x &+ 1 }

// x21 as an ordinary register in a function that throws nothing
@inline(never) public func plainRegs(_ a: AnyObject?, _ b: AnyObject?, _ c: AnyObject?, _ d: AnyObject?, _ f: () -> Void) -> Int {
    f()
    var n = 0
    if a != nil { n &+= 1 }
    if b != nil { n &+= 2 }
    if c != nil { n &+= 4 }
    if d != nil { n &+= 8 }
    f()
    return n
}
@inline(never) public func plainRegsDirect(_ a: AnyObject?, _ b: AnyObject?, _ c: AnyObject?, _ d: AnyObject?) -> Int {
    sink(1)
    var n = 0
    if a != nil { n &+= 1 }
    if b != nil { n &+= 2 }
    if c != nil { n &+= 4 }
    if d != nil { n &+= 8 }
    sink(n)
    return n
}

// a throw caught in the same function
public func localCatch(_ x: Int) -> Int { do { if x < 0 { throw E1.a }; return x } catch { return 5 } }
public func localCatchT(_ x: Int) throws -> Int {
    do { if x < 0 { throw E1.a }; return try u1(x) } catch E1.a { return 5 }
}
// typed throws of computed and passed values
@inline(never) public func tSel(_ x: Int) throws(E1) -> Int { if x < 0 { throw x < -9 ? .a : .c }; return x }
@inline(never) public func tPass(_ x: Int, _ e: E1) throws(E1) -> Int { if x < 0 { throw e }; return x }
@inline(never) public func tRaw(_ x: Int) throws(ER) -> Int { if x < 0 { throw .high }; if x == 0 { throw .mid }; return x }
@inline(never) public func tOne(_ x: Int) throws(EOne) -> Int { if x < 0 { throw .only }; return x }
@inline(never) public func tCode(_ x: Int) throws(Code) -> Int { if x < 0 { throw Code(raw: 2) }; return x }
@inline(never) public func tEnumD(_ x: Int) throws(E1) -> Double { if x < 0 { throw .b }; return Double(x) }
@inline(never) public func tEnumStr(_ x: Int) throws(E1) -> String { if x < 0 { throw .c }; return String(x) }
public func useCode(_ x: Int) -> Int { do { return try tCode(x) } catch { return error.raw &+ 1000 } }
public func useRaw(_ x: Int) -> Int { do { return try tRaw(x) } catch { return error.rawValue } }

// typed throws through a closure value and a class method
public func viaClosure(_ x: Int, _ f: (Int) throws(E1) -> Int) -> Int {
    do { return try f(x) &+ 1 } catch { return error == .b ? -10 : -11 }
}
open class K { public init() {}
    open func run(_ x: Int) throws(E1) -> Int { if x < 0 { throw .a }; return x }
    open func runU(_ x: Int) throws -> Int { if x < 0 { throw E1.a }; return x } }
public func viaClass(_ k: K, _ x: Int) -> Int { do { return try k.run(x) &+ 2 } catch { return error == .c ? -20 : -21 } }
public func viaClassU(_ k: K, _ x: Int) -> Int { do { return try k.runU(x) &+ 2 } catch { return -22 } }
public func viaClosureU(_ x: Int, _ f: (Int) throws -> Int) -> Int { do { return try f(x) &+ 1 } catch { return -30 } }

// error existential use
public func codeOf(_ e: any Error) -> Int { e._code }
public func describe(_ x: Int) -> String { do { _ = try u1(x); return "ok" } catch { return "\(error)" } }
public func asNS(_ x: Int) -> Int { do { return try u1(x) } catch let e as NSError { return e.code } }
public func nsDomain(_ x: Int) -> Int { do { return try u1(x) } catch { return (error as NSError).domain.count } }
public func localized(_ x: Int) -> Int { do { return try u1(x) } catch { return error.localizedDescription.count } }
public func throwNS(_ x: Int) throws -> Int { if x < 0 { throw NSError(domain: "d", code: x, userInfo: nil) }; return x }
public func castPayload(_ x: Int) -> Int { do { return try u1(x) } catch let e as Code { return e.raw } catch let e as ER { return e.rawValue } catch { return -1 } }

// Result
public func viaResult(_ x: Int) -> Int { let r = Result { try u1(x) }; switch r { case .success(let v): return v; case .failure: return -40 } }
public func getResult(_ r: Result<Int, E1>) throws -> Int { try r.get() }

// async
@inline(never) public func au(_ x: Int) async throws -> Int { if x < 0 { throw E1.b }; return x &+ 1 }
@inline(never) public func at(_ x: Int) async throws(E1) -> Int { if x < 0 { throw .c }; return x &+ 1 }
public func useAu(_ x: Int) async -> Int { do { return try await au(x) &+ 3 } catch { return -50 } }
public func useAt(_ x: Int) async -> Int { do { return try await at(x) &+ 3 } catch { return error == .c ? -60 : -61 } }
public func fwdAu(_ x: Int) async throws -> Int { try await au(x) &+ 7 }
