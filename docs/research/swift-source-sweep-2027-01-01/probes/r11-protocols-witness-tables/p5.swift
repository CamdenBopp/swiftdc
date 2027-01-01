// Probe 5: does a formal of each type before the existential or generic formals move the witness tables where swiftdc expects?
public protocol Q { func q0() -> Int; func q1() -> Int; func q2() -> Int }
public protocol R { func r0() -> Int; func r1() -> Int; func r2() -> Int }
public protocol CBP: AnyObject { func c0() -> Int }
public struct Mix { var a: Int; var d: Double }
public struct DD { var a: Double; var b: Double }
public struct Empty {}
public enum E2 { case a(Int), b(String) }
public struct Three { var a: Int, b: Int, c: Int }
public struct Big { var a: Int, b: Int, c: Int, d: Int, e: Int }

@inline(never) public func exOptInt(_ x: Int?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geOptInt<T: Q, U: R>(_ x: Int?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exTup(_ x: (Int, Int), _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geTup<T: Q, U: R>(_ x: (Int, Int), _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exSub(_ x: Substring, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geSub<T: Q, U: R>(_ x: Substring, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exClo(_ x: () -> Int, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geClo<T: Q, U: R>(_ x: () -> Int, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exArr(_ x: [Int], _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geArr<T: Q, U: R>(_ x: [Int], _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exDbl(_ x: Double, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geDbl<T: Q, U: R>(_ x: Double, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exOptFlt(_ x: Float?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geOptFlt<T: Q, U: R>(_ x: Float?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exChr(_ x: Character, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geChr<T: Q, U: R>(_ x: Character, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exErr(_ x: any Error, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geErr<T: Q, U: R>(_ x: any Error, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exMeta(_ x: any Q.Type, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geMeta<T: Q, U: R>(_ x: any Q.Type, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exI128(_ x: Int128, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geI128<T: Q, U: R>(_ x: Int128, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exOptBool(_ x: Bool?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geOptBool<T: Q, U: R>(_ x: Bool?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exInout(_ x: inout Int, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geInout<T: Q, U: R>(_ x: inout Int, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exOptObj(_ x: AnyObject?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geOptObj<T: Q, U: R>(_ x: AnyObject?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exSimd(_ x: SIMD4<Float>, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geSimd<T: Q, U: R>(_ x: SIMD4<Float>, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exMix(_ x: Mix, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geMix<T: Q, U: R>(_ x: Mix, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exDD(_ x: DD, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geDD<T: Q, U: R>(_ x: DD, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exEmpty(_ x: Empty, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geEmpty<T: Q, U: R>(_ x: Empty, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exVoid(_ x: (), _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geVoid<T: Q, U: R>(_ x: (), _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exE2(_ x: E2, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geE2<T: Q, U: R>(_ x: E2, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exThree(_ x: Three, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geThree<T: Q, U: R>(_ x: Three, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exBig(_ x: Big, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geBig<T: Q, U: R>(_ x: Big, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exOptStr(_ x: String?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geOptStr<T: Q, U: R>(_ x: String?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exCBX(_ x: any CBP, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geCBX<T: Q, U: R>(_ x: any CBP, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exStr(_ x: String, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geStr<T: Q, U: R>(_ x: String, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exOptEx(_ x: (any Q)?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geOptEx<T: Q, U: R>(_ x: (any Q)?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exDict(_ x: [Int: Int], _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geDict<T: Q, U: R>(_ x: [Int: Int], _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exU8(_ x: UInt8, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geU8<T: Q, U: R>(_ x: UInt8, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exRng(_ x: Range<Int>, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geRng<T: Q, U: R>(_ x: Range<Int>, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exOptDbl(_ x: Double?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geOptDbl<T: Q, U: R>(_ x: Double?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exNever(_ x: Never?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geNever<T: Q, U: R>(_ x: Never?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exUnm(_ x: Unmanaged<AnyObject>, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geUnm<T: Q, U: R>(_ x: Unmanaged<AnyObject>, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exKP(_ x: KeyPath<Mix, Int>, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geKP<T: Q, U: R>(_ x: KeyPath<Mix, Int>, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exFn2(_ x: @convention(c) () -> Void, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geFn2<T: Q, U: R>(_ x: @convention(c) () -> Void, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exOptTup(_ x: (Int, Int)?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geOptTup<T: Q, U: R>(_ x: (Int, Int)?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exThin(_ x: Empty.Type, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geThin<T: Q, U: R>(_ x: Empty.Type, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
@inline(never) public func exRes(_ x: Result<Int, Never>, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() }
@inline(never) public func geRes<T: Q, U: R>(_ x: Result<Int, Never>, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() }
