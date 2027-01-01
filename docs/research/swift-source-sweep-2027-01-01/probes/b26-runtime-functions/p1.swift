// Probe 1: runtime entry points around class references.
public final class Node {
    public var next: Node?
    public var value: Int
    public weak var back: Node?
    public unowned var owner: Node
    public init(value: Int, owner: Node) { self.value = value; self.owner = owner }
}
@inline(never) public func sink(_ n: Node) {}
@inline(never) public func sink2(_ a: Node, _ b: Node) {}

// retain returns its argument: result forwarded into a second call
@inline(never) public func keepTwice(_ n: Node) -> Node {
    sink2(n, n)
    return n
}
@inline(never) public func loadWeak(_ n: Node) -> Node? { n.back }
@inline(never) public func storeWeak(_ n: Node, _ m: Node?) { n.back = m }
@inline(never) public func loadUnowned(_ n: Node) -> Node { n.owner }
@inline(never) public func storeUnowned(_ n: Node, _ m: Node) { n.owner = m }
@inline(never) public func unique(_ n: inout Node) -> Bool { isKnownUniquelyReferenced(&n) }
@inline(never) public func castAny(_ a: AnyObject) -> Node? { a as? Node }
@inline(never) public func castForce(_ a: AnyObject) -> Node { a as! Node }
@inline(never) public func typeOf(_ a: AnyObject) -> AnyObject.Type { type(of: a) }
@inline(never) public func capture(_ x: Int) -> () -> Int { var y = x; return { y += 1; return y } }
public enum E: Error { case a, b(Int) }
@inline(never) public func thrower(_ x: Int) throws -> Int { if x < 0 { throw E.b(x) }; return x }
@inline(never) public func catcher(_ x: Int) -> Int { do { return try thrower(x) } catch { return -1 } }
@inline(never) public func forceTry(_ x: Int) -> Int { try! thrower(x) }
@inline(never) public func arr(_ a: [Node]) -> [Node] { var b = a; b.append(a[0]); return b }
@inline(never) public func retainN(_ n: Node) -> (Node, Node, Node, Node) { (n, n, n, n) }
