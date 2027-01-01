import Foundation

// Internal classes, to be read after `strip -x`: only metadata names them.
class Node {
    var v: Int = 1
    var w: Int = 2
    required init() {}
    func weight() -> Int { v }
    func make() -> Node? { nil }
    func describe(_ k: Int) -> Int { k &+ v }
}

// Overrides: entries of the override table, not the vtable.
// `make` is covariant (Heavy for Node?), so its entry is a vtable thunk.
final class Heavy: Node {
    var extra: Int = 40
    override func weight() -> Int { extra &+ 1 }
    override func make() -> Heavy { self }
    override func describe(_ k: Int) -> Int { extra &+ k }
}

class Mid: Node {
    var m: Int = 9
    override func weight() -> Int { m }
    func own() -> Int { m &+ 1 }
}

// Two classes sharing a simple name under different parents.
enum NSA { class Item { var p = 1; func f() -> Int { p } } }
enum NSB { class Item { var q: String = ""; var r = 2; func f() -> Int { r } } }

// Default actor: storage precedes the declared fields.
actor Counter {
    var n = 0
    var k = 5
    func bump() -> Int { n &+= 1; return n &+ k }
}

// Imported types whose descriptors this image emits.
struct UsesImported {
    var opts: [NSRegularExpression.Options] = []
    var cf: [CFString] = []
    var pt: CGPoint = CGPoint(x: 0, y: 0)
}

@inline(never) public func run(_ n: Int) -> Int {
    let a: [Node] = [Node(), Heavy(), Mid()]
    var t = 0
    for x in a {
        t &+= x.weight() &+ x.describe(n)
        if x.make() != nil { t &+= 1 }
    }
    t &+= NSA.Item().f() &+ NSB.Item().f() &+ Mid().own()
    let u = UsesImported()
    return t &+ u.opts.count &+ u.cf.count
}

@inline(never) public func runActor() async -> Int { await Counter().bump() }
