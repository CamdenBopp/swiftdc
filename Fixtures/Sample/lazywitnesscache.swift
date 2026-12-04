// A lazy protocol witness table accessor caches the table on first use:
// `ldr x0, [cache]; cbz x0, slow; ret; slow: bl <metadata accessor>; mov
// x1, x0; adr x0, <conformance>; bl swift_getWitnessTable; stlr x0,
// [cache]; ret`. True behaviour: the cache is filled with
// swift_getWitnessTable's result, never with the zero x0 was just tested
// to hold. Set<Key> makes `makeSet` need Key's Hashable table.
public struct Key: Hashable { public var a: Int }
@inline(never) public func makeSet(_ k: Key) -> Set<Key> { [k] }
