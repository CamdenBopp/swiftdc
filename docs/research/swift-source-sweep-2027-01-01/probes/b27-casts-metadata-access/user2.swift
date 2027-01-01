import Foundation
import Other
// Probe: (1) an imported generic accessor whose key argument is a join of two
// values; (2) cast targets built at run time; (3) ObjC allocation and class refs.
public var side = 0
public var keep: Any.Type = Int.self
@inline(never) public func noteA() { side &+= 1 }
@inline(never) public func noteB() { side &+= 2 }
@inline(never) public func sink(_ t: Any.Type) { keep = t }
public protocol P { func p() -> Int }
public class Base { public init() {} }
public class Derived: Base {}

// True: c ? (o is BoxC<A>) : (o is BoxC<B>). The two arms differ only in the key argument.
@inline(never) public func joined<A, B>(_ o: AnyObject, _ c: Bool, _: A.Type, _: B.Type) -> Bool {
    if c { noteA(); return o is BoxC<A> } else { noteB(); return o is BoxC<B> }
}
@inline(never) public func joinedAs<A, B>(_ o: AnyObject, _ c: Bool, _: A.Type, _: B.Type) -> AnyObject? {
    if c { noteA(); return o as? BoxC<A> } else { noteB(); return o as? BoxC<B> }
}
@inline(never) public func joinedS<A, B>(_ a: Any, _ c: Bool, _: A.Type, _: B.Type) -> Bool {
    if c { noteA(); return a is BoxS<A> } else { noteB(); return a is BoxS<B> }
}
// Targets that are not a nominal type's own metadata.
@inline(never) public func toArray(_ a: Any) -> [Int]? { a as? [Int] }
@inline(never) public func toTuple(_ a: Any) -> (Int, String)? { a as? (Int, String) }
@inline(never) public func toFn(_ a: Any) -> (() -> Int)? { a as? () -> Int }
@inline(never) public func toOptional(_ a: Any) -> Int?? { a as? Int? }
@inline(never) public func toExMeta(_ a: Any) -> (any P.Type)? { a as? any P.Type }
@inline(never) public func arrDown(_ a: [Base]) -> [Derived]? { a as? [Derived] }
@inline(never) public func toStr(_ o: AnyObject) -> String? { o as? String }
@inline(never) public func toAnyHashable(_ a: Any) -> AnyHashable? { a as? AnyHashable }
// ObjC allocation, class references, ObjC metadata.
public class Sub: NSObject { public var n = 1 }
@inline(never) public func mkSub() -> Sub { Sub() }
@inline(never) public func mkDate() -> NSObject { NSObject() }
@inline(never) public func nsMeta() { sink(NSString.self) }
@inline(never) public func nsClass() -> AnyClass { NSString.self }
@inline(never) public func dynType(_ a: Any) -> Any.Type { type(of: a) }
@inline(never) public func objType(_ o: AnyObject) -> AnyObject.Type { type(of: o) }
