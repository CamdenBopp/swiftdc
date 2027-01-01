import Foundation
// Probe: every dynamic-cast lowering in lib/IRGen/GenCast.cpp.
public class Base { public var x = 1; public init() {} }
public class Derived: Base { public var y = 2 }
public final class Leaf: Base {}
public protocol P { func p() -> Int }
public protocol Q: AnyObject { func q() -> Int }
public protocol Q2: AnyObject { func q2() -> Int }
@objc public protocol OP { func op() }
public struct S: P { public var v: Int; public func p() -> Int { v } }
public enum E: Error { case a, b }

@inline(never) public func classCond(_ b: Base) -> Derived? { b as? Derived }
@inline(never) public func classForce(_ b: Base) -> Derived { b as! Derived }
@inline(never) public func classIs(_ b: Base) -> Bool { b is Derived }
@inline(never) public func finalCond(_ b: Base) -> Leaf? { b as? Leaf }
@inline(never) public func anyObjCond(_ o: AnyObject) -> Derived? { o as? Derived }
@inline(never) public func anyObjForce(_ o: AnyObject) -> Derived { o as! Derived }
@inline(never) public func objcCond(_ o: AnyObject) -> NSString? { o as? NSString }
@inline(never) public func objcForce(_ o: AnyObject) -> NSNumber { o as! NSNumber }
@inline(never) public func objcFromObjC(_ o: NSObject) -> NSString? { o as? NSString }
@inline(never) public func anyCond(_ a: Any) -> Int? { a as? Int }
@inline(never) public func anyForce(_ a: Any) -> String { a as! String }
@inline(never) public func anyIs(_ a: Any) -> Bool { a is S }
@inline(never) public func toProto(_ a: Any) -> P? { a as? P }
@inline(never) public func classToProto(_ b: Base) -> Q? { b as? Q }
@inline(never) public func classToProtoForce(_ b: Base) -> Q { b as! Q }
@inline(never) public func classToTwoProto(_ b: Base) -> (Q & Q2)? { b as? (Q & Q2) }
@inline(never) public func toObjCProto(_ o: AnyObject) -> OP? { o as? OP }
@inline(never) public func toObjCProtoForce(_ o: AnyObject) -> OP { o as! OP }
@inline(never) public func metaCond(_ t: Base.Type) -> Derived.Type? { t as? Derived.Type }
@inline(never) public func metaForce(_ t: Base.Type) -> Derived.Type { t as! Derived.Type }
@inline(never) public func anyTypeToClass(_ t: Any.Type) -> Base.Type? { t as? Base.Type }
@inline(never) public func metaToObj(_ t: Any.Type) -> AnyObject? { t as? AnyObject }
@inline(never) public func metaToProto(_ t: AnyObject.Type) -> Q.Type? { t as? Q.Type }
@inline(never) public func objcMeta(_ t: AnyObject.Type) -> NSString.Type? { t as? NSString.Type }
@inline(never) public func generic<T>(_ t: T) -> Int? { t as? Int }
@inline(never) public func genericTo<T>(_ a: Any, _: T.Type) -> T? { a as? T }
@inline(never) public func superclassExist(_ a: AnyObject) -> (Base & Q)? { a as? (Base & Q) }
@inline(never) public func optClass(_ b: Base?) -> Derived? { b as? Derived }
@inline(never) public func exactCheck(_ b: Base) -> Int { type(of: b) == Derived.self ? 1 : 0 }
@inline(never) public func twoCasts(_ b: Base) -> Int {
    if let d = b as? Derived { return d.y }
    if let l = b as? Leaf { return l.x }
    return 0
}
@inline(never) public func catchE(_ f: () throws -> Void) -> Int {
    do { try f(); return 0 } catch let e as E { return e == .a ? 1 : 2 } catch { return 3 }
}
// Speculative devirtualization: checked_cast_br [exact] lowers to an isa compare.
public class Shape { public init() {}; public func area() -> Int { 1 } }
public class Sq: Shape { override public func area() -> Int { 4 } }
public class Tri: Shape { override public func area() -> Int { 3 } }
@inline(never) public func callArea(_ s: Shape) -> Int { s.area() }
