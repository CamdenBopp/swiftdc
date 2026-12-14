// A private type's demangled name ends in its discriminator group:
// `PrivateTypeName.(Node in _<hash>)`. A call of its metadata accessor
// whose value is an argument keeps the whole name.
public final class Cache<Key: Hashable, Value> {
    private final class Node { var key: Key; var value: Value
        init(key: Key, value: Value) { self.key = key; self.value = value } }
    private var nodes: [Key: Node] = [:]
    public init() {}
    @inline(never) public func put(_ key: Key, _ value: Value) { nodes[key] = Node(key: key, value: value) }
    @inline(never) public func count() -> Int { nodes.count }
}
private final class Plain { var x = 1 }
@inline(never) public func makePlain() -> AnyObject { Plain() }
