// Probe 6: internal throwing functions, rendered after the local symbols are stripped. Own code.
enum E1: Error { case a, b, c }
struct ES: Error { var x: Int; var y: Int }
@inline(never) func sink(_ x: Int) { print(x) }
@inline(never) func report(_ e: E1) { print(e) }
@inline(never) func u1(_ x: Int) throws -> Int { if x < 0 { throw E1.b }; return x &+ 1 }
@inline(never) func t1(_ x: Int) throws(E1) -> Int { if x < 0 { throw .c }; return x &+ 1 }
@inline(never) func t2(_ x: Int) throws(ES) -> Int { if x < 0 { throw ES(x: x, y: 9) }; return x &+ 2 }
@inline(never) func passOn(_ x: Int) throws -> Int { let a = try u1(x); sink(a); return a &+ 1 }
@inline(never) func catcher(_ x: Int) -> Int { do { return try u1(x) &+ 5 } catch { return -1 } }
@inline(never) func tcatcher(_ x: Int) -> Int { do { return try t1(x) &+ 6 } catch { report(error); return -2 } }
@inline(never) func tpass(_ x: Int) throws(E1) -> Int { let a = try t1(x); sink(a); return a &+ 3 }
@inline(never) func t2catcher(_ x: Int) -> Int { do { return try t2(x) } catch { return error.x &+ error.y } }
@inline(never) func optional(_ x: Int) -> Int? { try? u1(x) }
@inline(never) func forced(_ x: Int) -> Int { try! u1(x) }
public func entry(_ x: Int) -> Int {
    var s = catcher(x) &+ tcatcher(x) &+ t2catcher(x) &+ (optional(x) ?? 0) &+ forced(x &+ 100)
    s &+= (try? passOn(x)) ?? 0
    s &+= (try? tpass(x)) ?? 0
    return s
}
