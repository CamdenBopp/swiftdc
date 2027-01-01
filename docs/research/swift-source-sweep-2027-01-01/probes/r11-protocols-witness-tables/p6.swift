// Probe 6: as probe 5, with a distinct constant in each body so identical code folding cannot merge them at -O.
public protocol Q { func q0() -> Int; func q1() -> Int; func q2() -> Int }
public protocol R { func r0() -> Int; func r1() -> Int; func r2() -> Int }
public protocol CBP: AnyObject { func c0() -> Int }
public protocol CB2: AnyObject { func d0() -> Int }
public final class K {}
public struct DD { var a: Double; var b: Double }
public struct FF { var a: Float; var b: Float }
public struct D1 { var a: Double }
public struct H4 { var a: Double, b: Double, c: Double, d: Double }
public struct DI { var a: Double; var b: Int }
public struct Empty {}
public enum One { case only }
public enum NoPay { case a, b, c }
public enum E2 { case a(Int), b(String) }
public struct Three { var a: Int, b: Int, c: Int }
public struct WeakBox { weak var k: K? }

@inline(never) public func exDD(_ x: DD, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1000 }
@inline(never) public func geDD<T: Q, U: R>(_ x: DD, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2000 }
@inline(never) public func exEmpty(_ x: Empty, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1001 }
@inline(never) public func geEmpty<T: Q, U: R>(_ x: Empty, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2001 }
@inline(never) public func exCBX(_ x: any CBP, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1002 }
@inline(never) public func geCBX<T: Q, U: R>(_ x: any CBP, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2002 }
@inline(never) public func exFF(_ x: FF, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1003 }
@inline(never) public func geFF<T: Q, U: R>(_ x: FF, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2003 }
@inline(never) public func exD1(_ x: D1, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1004 }
@inline(never) public func geD1<T: Q, U: R>(_ x: D1, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2004 }
@inline(never) public func exH4(_ x: H4, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1005 }
@inline(never) public func geH4<T: Q, U: R>(_ x: H4, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2005 }
@inline(never) public func exOne(_ x: One, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1006 }
@inline(never) public func geOne<T: Q, U: R>(_ x: One, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2006 }
@inline(never) public func exNoPay(_ x: NoPay, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1007 }
@inline(never) public func geNoPay<T: Q, U: R>(_ x: NoPay, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2007 }
@inline(never) public func exEmptyOpt(_ x: Empty?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1008 }
@inline(never) public func geEmptyOpt<T: Q, U: R>(_ x: Empty?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2008 }
@inline(never) public func exCB2(_ x: any CBP & CB2, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1009 }
@inline(never) public func geCB2<T: Q, U: R>(_ x: any CBP & CB2, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2009 }
@inline(never) public func exObj(_ x: AnyObject, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1010 }
@inline(never) public func geObj<T: Q, U: R>(_ x: AnyObject, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2010 }
@inline(never) public func exCls(_ x: K, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1011 }
@inline(never) public func geCls<T: Q, U: R>(_ x: K, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2011 }
@inline(never) public func exDI(_ x: DI, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1012 }
@inline(never) public func geDI<T: Q, U: R>(_ x: DI, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2012 }
@inline(never) public func exEmptyTup(_ x: (Empty, Empty), _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1013 }
@inline(never) public func geEmptyTup<T: Q, U: R>(_ x: (Empty, Empty), _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2013 }
@inline(never) public func exMeta(_ x: any Q.Type, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1014 }
@inline(never) public func geMeta<T: Q, U: R>(_ x: any Q.Type, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2014 }
@inline(never) public func exOptBool(_ x: Bool?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1015 }
@inline(never) public func geOptBool<T: Q, U: R>(_ x: Bool?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2015 }
@inline(never) public func exChr(_ x: Character, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1016 }
@inline(never) public func geChr<T: Q, U: R>(_ x: Character, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2016 }
@inline(never) public func exTup(_ x: (Int, Int), _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1017 }
@inline(never) public func geTup<T: Q, U: R>(_ x: (Int, Int), _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2017 }
@inline(never) public func exI128(_ x: Int128, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1018 }
@inline(never) public func geI128<T: Q, U: R>(_ x: Int128, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2018 }
@inline(never) public func exThree(_ x: Three, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1019 }
@inline(never) public func geThree<T: Q, U: R>(_ x: Three, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2019 }
@inline(never) public func exRng(_ x: Range<Int>, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1020 }
@inline(never) public func geRng<T: Q, U: R>(_ x: Range<Int>, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2020 }
@inline(never) public func exOptEx(_ x: (any Q)?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1021 }
@inline(never) public func geOptEx<T: Q, U: R>(_ x: (any Q)?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2021 }
@inline(never) public func exRes(_ x: Result<Int, Never>, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1022 }
@inline(never) public func geRes<T: Q, U: R>(_ x: Result<Int, Never>, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2022 }
@inline(never) public func exSubS(_ x: Substring, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1023 }
@inline(never) public func geSubS<T: Q, U: R>(_ x: Substring, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2023 }
@inline(never) public func exE2(_ x: E2, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1024 }
@inline(never) public func geE2<T: Q, U: R>(_ x: E2, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2024 }
@inline(never) public func exThin(_ x: Empty.Type, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1025 }
@inline(never) public func geThin<T: Q, U: R>(_ x: Empty.Type, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2025 }
@inline(never) public func exOptTup(_ x: (Int, Int)?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1026 }
@inline(never) public func geOptTup<T: Q, U: R>(_ x: (Int, Int)?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2026 }
@inline(never) public func exWk(_ x: WeakBox, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1027 }
@inline(never) public func geWk<T: Q, U: R>(_ x: WeakBox, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2027 }
@inline(never) public func exFl(_ x: Float, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1028 }
@inline(never) public func geFl<T: Q, U: R>(_ x: Float, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2028 }
@inline(never) public func exClsOpt(_ x: K?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1029 }
@inline(never) public func geClsOpt<T: Q, U: R>(_ x: K?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2029 }
@inline(never) public func exExQ(_ x: any Q, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1030 }
@inline(never) public func geExQ<T: Q, U: R>(_ x: any Q, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2030 }
@inline(never) public func exCBOpt(_ x: (any CBP)?, _ a: any Q, _ b: any R) -> Int { a.q1() &+ b.r2() &+ 1031 }
@inline(never) public func geCBOpt<T: Q, U: R>(_ x: (any CBP)?, _ t: T, _ u: U) -> Int { t.q1() &+ u.r2() &+ 2031 }
