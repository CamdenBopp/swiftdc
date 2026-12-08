// Sprint #114 (G08-a): an in-image generic type's metadata accessor call
// takes the request and the key arguments its descriptor counts.
//
// Lowering exercised (arm64, swiftcc): a generic nominal type's metadata
// accessor takes the MetadataRequest word in x0 and its generic key
// arguments (type metadata first, then witness tables, in requirement
// order) in x1, x2, x3 when there are at most three; with FOUR OR MORE key
// arguments the caller builds the key array on its stack and passes a
// POINTER to it in x1 (IRGen NumDirectGenericTypeMetadataAccessFunctionArgs
// == 3). A non-generic accessor takes only the request in x0. Every
// accessor returns MetadataResponse { x0 = metadata, x1 = state }.
//
// True key lists:
//   S1<A>            x0=req, x1=A
//   S2<A,B>          x0=req, x1=A, x2=B
//   S3<A,B,C>        x0=req, x1=A, x2=B, x3=C
//   SP<A: P>         x0=req, x1=A, x2=A:P witness table
//   SPQ<A: P, B: Q>  x0=req, x1=&[A, B, A:P, B:Q]   (4 keys: by pointer)
//   C1<A>, C2<A,B>, C3<A,B,C>, CP<A: P>  as the structs
//   E1<A>, E2<A,B>, E3<A,B,C>, EP<A: P>  as the structs
//   PlainS, PlainC   x0=req only
//   VQ<A, each T>    x0=req, x1=A, x2=the pack's length, x3=the pack
//

public protocol P { func p() -> Int }
public protocol Q { func q() -> Int }
extension Int: P { public func p() -> Int { self } }
extension Bool: Q { public func q() -> Int { self ? 1 : 0 } }

public struct S1<A> { public var a: A; public init(a: A) { self.a = a } }
public struct S2<A, B> { public var a: A; public var b: B; public init(a: A, b: B) { self.a = a; self.b = b } }
public struct S3<A, B, C> { public var a: A; public var b: B; public var c: C
    public init(a: A, b: B, c: C) { self.a = a; self.b = b; self.c = c } }
public struct SP<A: P> { public var a: A; public init(a: A) { self.a = a } }
public struct SPQ<A: P, B: Q> { public var a: A; public var b: B; public init(a: A, b: B) { self.a = a; self.b = b } }

public final class C1<A> { public var a: A; public init(a: A) { self.a = a } }
public final class C2<A, B> { public var a: A; public var b: B; public init(a: A, b: B) { self.a = a; self.b = b } }
public final class C3<A, B, C> { public var a: A; public var b: B; public var c: C
    public init(a: A, b: B, c: C) { self.a = a; self.b = b; self.c = c } }
public final class CP<A: P> { public var a: A; public init(a: A) { self.a = a } }

public enum E1<A> { case none, one(A) }
public enum E2<A, B> { case l(A), r(B) }
public enum E3<A, B, C> { case x(A), y(B), z(C) }
public enum EP<A: P> { case none, one(A) }

public struct PlainS { public var x: Int; public var y: String }
public final class PlainC { public var x: Int = 0; public init() {} }

@inline(never) public func sink(_ t: Any.Type) { print(t) }

// Concrete instantiations.
@inline(never) public func concS1() { sink(S1<Int>.self) }
@inline(never) public func concS2() { sink(S2<Int, Bool>.self) }
@inline(never) public func concS3() { sink(S3<Int, Bool, String>.self) }
@inline(never) public func concSP() { sink(SP<Int>.self) }
@inline(never) public func concSPQ() { sink(SPQ<Int, Bool>.self) }
@inline(never) public func concC1() { sink(C1<Int>.self) }
@inline(never) public func concC2() { sink(C2<Int, Bool>.self) }
@inline(never) public func concC3() { sink(C3<Int, Bool, String>.self) }
@inline(never) public func concCP() { sink(CP<Int>.self) }
@inline(never) public func concE1() { sink(E1<Int>.self) }
@inline(never) public func concE2() { sink(E2<Int, Bool>.self) }
@inline(never) public func concE3() { sink(E3<Int, Bool, String>.self) }
@inline(never) public func concEP() { sink(EP<Int>.self) }
@inline(never) public func concPlainS() { sink(PlainS.self) }
@inline(never) public func concPlainC() { sink(PlainC.self) }

// Forwarded generic arguments: the caller's own metadata/witness
// parameters become the keys. fwdS2swap passes them in SWAPPED order.
@inline(never) public func fwdS1<T>(_: T.Type) { sink(S1<T>.self) }
@inline(never) public func fwdS2<T, U>(_: T.Type, _: U.Type) { sink(S2<T, U>.self) }
@inline(never) public func fwdS2swap<T, U>(_: T.Type, _: U.Type) { sink(S2<U, T>.self) }
@inline(never) public func fwdS2half<T>(_: T.Type) { sink(S2<T, Int>.self) }
@inline(never) public func fwdS3<T, U, V>(_: T.Type, _: U.Type, _: V.Type) { sink(S3<T, U, V>.self) }
@inline(never) public func fwdSP<T: P>(_: T.Type) { sink(SP<T>.self) }
@inline(never) public func fwdSPQ<T: P, U: Q>(_: T.Type, _: U.Type) { sink(SPQ<T, U>.self) }
@inline(never) public func fwdC1<T>(_: T.Type) { sink(C1<T>.self) }
@inline(never) public func fwdC2<T, U>(_: T.Type, _: U.Type) { sink(C2<T, U>.self) }
@inline(never) public func fwdC3<T, U, V>(_: T.Type, _: U.Type, _: V.Type) { sink(C3<T, U, V>.self) }
@inline(never) public func fwdCP<T: P>(_: T.Type) { sink(CP<T>.self) }
@inline(never) public func fwdE1<T>(_: T.Type) { sink(E1<T>.self) }
@inline(never) public func fwdE2<T, U>(_: T.Type, _: U.Type) { sink(E2<T, U>.self) }
@inline(never) public func fwdE3<T, U, V>(_: T.Type, _: U.Type, _: V.Type) { sink(E3<T, U, V>.self) }
@inline(never) public func fwdEP<T: P>(_: T.Type) { sink(EP<T>.self) }

// A parameter pack's length and pointer are key arguments like any other.
public struct VQ<A, each T> { }
@inline(never) public func fwdVQ<A, each T>(_: A.Type, _: repeat (each T).Type) { sink(VQ<A, repeat each T>.self) }
