// Probe 1: error-handling shapes. Own code, written for this review.
public enum E1: Error { case a, b, c }
public enum EP: Error { case code(Int), pair(Int, Int) }
public struct ES: Error { public var x: Int; public var y: Int }
public struct EF: Error { public var d: Double }
public final class EC: Error { public var v: Int; public init(_ v: Int) { self.v = v } }
public struct Big { public var a, b, c, d, e: Int }

@inline(never) public func sink(_ x: Int) { print(x) }
@inline(never) public func u1(_ x: Int) throws -> Int { if x < 0 { throw E1.b }; return x &+ 1 }
@inline(never) public func u2(_ x: Int) throws -> Int { if x < 0 { throw ES(x: x, y: 7) }; return x &+ 2 }

// catch dispatch by pattern
public func catchPatterns(_ x: Int) -> Int {
    do { return try u1(x) }
    catch E1.a { return 10 }
    catch let e as ES { return e.x &+ e.y }
    catch is EC { return 30 }
    catch { return -1 }
}
// rethrow the caught error after work
public func catchRethrow(_ x: Int) throws -> Int {
    do { return try u1(x) } catch { sink(99); throw error }
}
// replace the error
public func catchReplace(_ x: Int) throws -> Int {
    do { return try u1(x) } catch { throw E1.c }
}
// two tries, one handler
public func twoTries(_ x: Int) throws -> Int {
    let a = try u1(x)
    let b = try u2(a)
    return a &+ b
}
public func twoTriesCatch(_ x: Int) -> Int {
    do { let a = try u1(x); let b = try u2(a); return a &+ b } catch { return -5 }
}
// an error existential made first and thrown later
public func throwExisting(_ x: Int, _ e: any Error) throws -> Int {
    if x == 0 { throw e }
    return x
}
public func pickAndThrow(_ x: Int) throws {
    let e: any Error = x > 0 ? E1.a : ES(x: x, y: 1)
    sink(x)
    throw e
}
public func throwClass(_ x: Int) throws -> Int { if x < 0 { throw EC(x) }; return x }
// try? / try!
public func tryOpt(_ x: Int) -> Int? { try? u1(x) }
public func tryOptDefault(_ x: Int) -> Int { (try? u1(x)) ?? -7 }
public func tryForce(_ x: Int) -> Int { try! u1(x) }
// rethrows
@inline(never) public func re(_ f: (Int) throws -> Int) rethrows -> Int { try f(3) &+ 1 }
public func useRe(_ x: Int) -> Int { re { $0 &+ x } }
public func useReThrowing(_ x: Int) throws -> Int { try re { try u1($0 &+ x) } }
// untyped with sret
@inline(never) public func uBig(_ x: Int) throws -> Big { if x < 0 { throw E1.a }; return Big(a: x, b: 1, c: 2, d: 3, e: 4) }
public func useBig(_ x: Int) -> Int { do { return try uBig(x).c } catch { return -2 } }

// typed, direct
@inline(never) public func tStruct(_ x: Int) throws(ES) -> Int { if x < 0 { throw ES(x: x, y: 5) }; return x &* 3 }
@inline(never) public func tStructD(_ x: Int) throws(ES) -> Double { if x < 0 { throw ES(x: x, y: 6) }; return Double(x) }
@inline(never) public func tClass(_ x: Int) throws(EC) -> Int { if x < 0 { throw EC(x) }; return x &+ 4 }
@inline(never) public func tPayload(_ x: Int) throws(EP) -> Int { if x < 0 { throw .code(x) }; if x == 0 { throw .pair(1, 2) }; return x &+ 5 }
@inline(never) public func tEnumPair(_ x: Int) throws(E1) -> (Int, Int) { if x < 0 { throw .c }; return (x, x &+ 1) }
@inline(never) public func tEnumBool(_ x: Int) throws(E1) -> Bool { if x < 0 { throw .b }; return x > 5 }
@inline(never) public func tEnumVoid(_ x: Int) throws(E1) { if x < 0 { throw .c }; sink(x) }
// typed, indirect error (float member)
@inline(never) public func tFloat(_ x: Int) throws(EF) -> Int { if x < 0 { throw EF(d: 1.5) }; return x &+ 6 }
// typed, indirect result
@inline(never) public func tBig(_ x: Int) throws(ES) -> Big { if x < 0 { throw ES(x: 1, y: 2) }; return Big(a: x, b: 1, c: 2, d: 3, e: 4) }
// generic typed
@inline(never) public func tGen<E: Error>(_ x: Int, _ f: (Int) throws(E) -> Int) throws(E) -> Int { try f(x) &+ 1 }

public func useStruct(_ x: Int) -> Int { do { return try tStruct(x) } catch { return error.x &- error.y } }
public func useStructD(_ x: Int) -> Double { do { return try tStructD(x) } catch { return Double(error.y) } }
public func useClass(_ x: Int) -> Int { do { return try tClass(x) } catch { return error.v } }
public func usePayload(_ x: Int) -> Int {
    do { return try tPayload(x) } catch { switch error { case .code(let c): return c; case .pair(let a, let b): return a &+ b } }
}
public func useEnumPair(_ x: Int) -> Int { do { let p = try tEnumPair(x); return p.0 &+ p.1 } catch { return error == .c ? 100 : 200 } }
public func useEnumBool(_ x: Int) -> Int { do { return try tEnumBool(x) ? 1 : 2 } catch { return 3 } }
public func useEnumVoid(_ x: Int) -> Int { do { try tEnumVoid(x); return 1 } catch { return error == .a ? 7 : 8 } }
public func useFloat(_ x: Int) -> Double { do { return Double(try tFloat(x)) } catch { return error.d } }
public func useBigT(_ x: Int) -> Int { do { return try tBig(x).e } catch { return error.y } }
public func useGen(_ x: Int) -> Int { do { return try tGen(x) { (v: Int) throws(E1) -> Int in if v < 0 { throw .a }; return v } } catch { return error == .a ? 11 : 12 } }
// typed to untyped conversion
public func widen(_ x: Int) throws -> Int { try tStruct(x) }
public func widenEnum(_ x: Int) throws -> Int { let p = try tEnumPair(x); return p.1 }
// typed forward
public func forwardT(_ x: Int) throws(ES) -> Int { try tStruct(x) &+ 1 }

// throwing class init
public final class Box { public var v: Int; public var w: Int
    public init(_ x: Int) throws { self.v = x; if x < 0 { throw E1.a }; self.w = try u1(x) } }
public func makeBox(_ x: Int) -> Int { (try? Box(x))?.w ?? -3 }
// loop with try
public func loopTry(_ n: Int) throws -> Int { var s = 0; for i in 0..<n { s &+= try u1(i &- 3) }; return s }
// protocol with throwing requirement
public protocol P { func run(_ x: Int) throws -> Int; func runT(_ x: Int) throws(E1) -> Int }
public struct PS: P { public var k: Int
    public func run(_ x: Int) throws -> Int { if x == k { throw E1.c }; return x }
    public func runT(_ x: Int) throws(E1) -> Int { if x == k { throw .b }; return x } }
public func viaP(_ p: any P, _ x: Int) -> Int { do { return try p.run(x) } catch { return -9 } }
public func viaPT(_ p: any P, _ x: Int) -> Int { do { return try p.runT(x) } catch { return error == .b ? -10 : -11 } }
