// Probe 8: the same layouts through standard library calls, as app code
// writes them.
@inline(never) public func consume(_ a: Int, _ b: Int) -> Int { a &- b }
@inline(never) public func note(_ s: String, _ k: Int) -> Int { s.utf8.count &+ k }

// [(Int, Int)].map with a capture: the closure takes x0 = &pair, x1 = k
public func mapPairs(_ ps: [(Int, Int)], _ k: Int) -> [Int] { ps.map { p in consume(k, p.0) } }
// [String].map with a capture: x0 = &string, x1 = k
public func mapStrings(_ ss: [String], _ k: Int) -> [Int] { ss.map { s in consume(k, 5) } }
// Dictionary.filter: the element is a (key: String, value: Int) tuple
public func filt(_ d: [String: Int], _ k: Int) -> [String: Int] { d.filter { kv in consume(k, kv.value) > 0 } }
// reduce: (Int, String) formals and a capture: x0 = &acc, x1 = &s, x2 = k (result through x8)
public func red(_ ss: [String], _ k: Int) -> Int { ss.reduce(0) { acc, s in consume(k, acc) } }
// a larger body, to see whether it survives as its own function at -O
public func mapBig(_ ps: [(Int, Int)], _ k: Int, _ j: Int) -> [Int] {
    ps.map { p in
        var t = consume(k, p.0)
        for i in 0..<j { t = consume(t, consume(p.1, i)); t = consume(consume(i, t), k) }
        for i in 0..<k { t = consume(t, consume(p.0, i)); t = consume(consume(i, t), j) }
        return consume(t, k)
    }
}
