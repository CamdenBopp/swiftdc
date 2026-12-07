// A metatype cast whose target is a generic system type instantiated with a
// forwarded parameter: `t is Array<T>.Type`. The code calls the Array
// accessor with the request and T's metadata (`mov x0, #0; mov x1, x2;
// bl $sSaMa`) and casts to its result. The target is `Array<T>`, never a
// non-generic `Swift.Array`, so the cast must not read `as? Swift.Array.Type`.
//
// TRUE:
//   isArrayOf(t, T.self)     t is Array<T>.Type
//   asOptionalOf(t, T.self)  t as? Optional<T>.Type
//   isDictOf(t, K, V)        t is Dictionary<K, V>.Type
//   isKeyPath(t)             t is AnyKeyPath.Type    (no key arguments: named)

@inline(never) public func isArrayOf<T>(_ t: Any.Type, _: T.Type) -> Bool { t is Array<T>.Type }
@inline(never) public func asOptionalOf<T>(_ t: Any.Type, _: T.Type) -> Optional<T>.Type? { t as? Optional<T>.Type }
@inline(never) public func isDictOf<K: Hashable, V>(_ t: Any.Type, _: K.Type, _: V.Type) -> Bool { t is Dictionary<K, V>.Type }
@inline(never) public func isKeyPath(_ t: Any.Type) -> Bool { t is AnyKeyPath.Type }
