// A key path to a subscript with a struct index gets thunk helpers:
// `key path getter/setter for KPH.G.subscript(KPH.Pair) -> Swift.Int : <A>KPH.G<A>`.
// The name prints the subscript's type, but the helper's own convention
// is x0 = the value's (getter: result) or new value's address, x1 = the
// base's address, x2 = the index packet, x3 = its size, and it returns
// nothing. In the -O setter `mov x20, x1` makes the base address the
// subscript setter's self.
public struct Pair: Hashable { public var x: Int; public var y: Int; public init(x: Int, y: Int) { self.x = x; self.y = y } }

public struct G<T> {
    public var storage: [Int] = [0, 0, 0]
    public var tag: T
    public init(_ tag: T) { self.tag = tag }
    public subscript(p: Pair) -> Int {
        get { storage[p.x] + p.y }
        set { storage[p.x] = newValue - p.y }
    }
}

public func pairPath() -> WritableKeyPath<G<Int>, Int> {
    \G<Int>[Pair(x: 1, y: 2)]
}
