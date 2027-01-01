// r16 probe B: key path call sites with live registers, ObjC ids, weak/generic storage, closures.
import Foundation
public struct S { public var a: Int; public var b: Int; public weak var w: O? }
public class O: NSObject {
    @objc public dynamic var title: String = ""
    @objc public var count: Int = 0
}
public final class Box<T> { public var value: T; public var n: Int = 0; public init(_ v: T) { value = v } }

// x1 (b) stays live into a call whose second argument the compiler leaves undefined.
@inline(never) public func kpLive(_ a: Int, _ b: Int) -> KeyPath<S, Int> { \S.a }
@inline(never) public func kpLive3(_ a: Int, _ b: Int) -> (KeyPath<S, Int>, Int) { (\S.b, b) }
@inline(never) public func kpObjC() -> KeyPath<O, String> { \O.title }
@inline(never) public func kpObjCCount() -> KeyPath<O, Int> { \O.count }
@inline(never) public func kpWeak() -> KeyPath<S, O?> { \S.w }
@inline(never) public func kpBox<T>(_: T.Type) -> KeyPath<Box<T>, T> { \Box<T>.value }
@inline(never) public func kpBoxN<T>(_: T.Type) -> KeyPath<Box<T>, Int> { \Box<T>.n }
@inline(never) public func kpBoxInt() -> KeyPath<Box<Int>, Int> { \Box<Int>.value }
@inline(never) public func asClosure() -> (S) -> Int { \S.a }
@inline(never) public func kvc() -> String? { (\O.title)._kvcKeyPathString }
@inline(never) public func getAnyLive(_ s: S, _ k: AnyKeyPath, _ z: Int, _ y: Int) -> Int { (s[keyPath: k] as? Int ?? 0) &+ z &+ y }
@inline(never) public func getPartialLive(_ s: S, _ k: PartialKeyPath<S>, _ z: Int, _ y: Int) -> Int { (s[keyPath: k] as? Int ?? 0) &+ z &+ y }
