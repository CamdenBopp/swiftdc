// A module whose name is spelled as a type parameter's (`M7`, as the
// demangler spells depth 0's `A`, `B` and depth 1's `A1`): every type of it
// prints `M7.Name`, which is no member type of a parameter.
//
// A generic free function's metadata and witness tables follow its formals
// in the integer registers (GenCall.cpp, expandParameters: "Next, the generic
// signature"), so their registers are counted from the words the formals
// take. Each function calls `t.q1()` and `u.r2()`: Q's requirement 1 through
// A's table, on `t`, and R's requirement 2 through B's table, on `u`. No
// body calls `q2` or `r1`.
//
// The words of the first formal, and so where T's metadata arrives:
//   wInt    Int                           x0          T in x3 (the control)
//   wDI     { Double, Int }               d0, x0      T in x3 (the control)
//   wDD     { Double, Double }            d0, d1      T in x2
//   wEmpty  {}                            nothing     T in x2
//   wBI     { Bool, Int }                 x0, x1      T in x4
//   wThree  { Int, Int, Int }             x0, x1, x2  T in x5
//   wCBX    any CBP (class-bound)         x0 object, x1 its table   T in x4
// wDD at -O: `ldr x8, [x4, #0x10]` is q1 through x4, the T: Q table, and
// `ldr x8, [x19, #0x18]` with x19 = x5 is r2 through the U: R table.
public protocol Q { func q0() -> Int; func q1() -> Int; func q2() -> Int }
public protocol R { func r0() -> Int; func r1() -> Int; func r2() -> Int }
public protocol CBP: AnyObject { func c0() -> Int }
public struct DD { var a: Double; var b: Double }
public struct DI { var a: Double; var b: Int }
public struct BI { var a: Bool; var b: Int }
public struct Three { var a: Int, b: Int, c: Int }
public struct Empty {}

@inline(never) public func wInt<T: Q, U: R>(_ x: Int, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3000 }
@inline(never) public func wDI<T: Q, U: R>(_ x: DI, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3001 }
@inline(never) public func wDD<T: Q, U: R>(_ x: DD, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3002 }
@inline(never) public func wEmpty<T: Q, U: R>(_ x: Empty, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3003 }
@inline(never) public func wBI<T: Q, U: R>(_ x: BI, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3004 }
@inline(never) public func wThree<T: Q, U: R>(_ x: Three, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3005 }
@inline(never) public func wCBX<T: Q, U: R>(_ x: any CBP, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 3006 }
