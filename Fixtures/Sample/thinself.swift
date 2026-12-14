// Retained self after a method becomes thin (sprint #94, C07-c).
//
// Lowering: function signature optimization changes a method's `self`
// (Owned To Guaranteed, or Exploded), so the clone loses its method
// representation and becomes thin (FunctionSignatureOpts.cpp,
// shouldModifySelfArgument). A thin function has no swiftself: the retained
// self is an ORDINARY argument after the formals (x1 after one Int formal),
// and x20 at the call is whatever the caller left there.
//
// Built by build.sh at -O: -Onone and -Osize emit no function signature
// specialization for this file, so there is no thin clone to render.

@inline(never) func sink(_ x: Int) { print(x) }
@inline(never) func opaque() -> Int { Int.random(in: 0..<5) }

final class Node {
    var weight: Int
    var next: Node?
    init(weight: Int) { self.weight = weight }

    // TRUE: returns self.weight &* 7 &+ n. Consuming self that is only read:
    // `Arg[1] = Owned To Guaranteed`, clone is thin, self in x1.
    @inline(never)
    __consuming func scaled(_ n: Int) -> Int {
        return weight &* 7 &+ n
    }

    // Control: unmodified method, self in x20. TRUE: weight &- 3 &+ n.
    @inline(never)
    func plain(_ n: Int) -> Int {
        return weight &- 3 &+ n
    }

    // Control: self dead (removed). TRUE: n &* 41.
    @inline(never)
    func ignoresSelf(_ n: Int) -> Int {
        return n &* 41
    }

    // TRUE: self.weight &+ 19. No formals: `Arg[0] = Owned To Guaranteed`,
    // thin, self in x0.
    @inline(never)
    __consuming func total() -> Int { weight &+ 19 }

    // TRUE: Int(d) &+ self.weight. Float formal in d0, so the thin self is
    // the FIRST general register, x0: `Arg[1] = Owned To Guaranteed`.
    @inline(never)
    __consuming func mixed(_ d: Double) -> Int { Int(d) &+ weight }

    // TRUE: a &- b &+ self.weight. Two formals: self in x2.
    @inline(never)
    __consuming func two(_ a: Int, _ b: Int) -> Int { a &- b &+ weight }

    // Control (throwing): TRUE: throws when n == 0, else weight &+ n.
    @inline(never)
    __consuming func checked(_ n: Int) throws -> Int {
        if n == 0 { throw Oops.zero }
        return weight &+ n
    }
}

enum Oops: Error { case zero }

class Open {
    var level: Int = 3
    // Non-final class: the vtable entry stays a method, the clone is thin.
    // TRUE: level &* 13 &+ n.
    @inline(never)
    final __consuming func open(_ n: Int) -> Int { level &* 13 &+ n }
}

struct Wrap {
    var node: Node
    // Control: one-word STRUCT self consumed. Its thin self is the Node
    // reference by value, not an address of a Wrap. TRUE: node.weight &+ 5 &+ n.
    @inline(never)
    __consuming func eaten(_ n: Int) -> Int { node.weight &+ 5 &+ n }
    // TRUE: node.weight &+ 11 &+ n. One-word struct self (x20 as a method);
    // `Arg[1] = Exploded` would make it thin with node in x1.
    @inline(never)
    func viaField(_ n: Int) -> Int {
        return node.weight &+ 11 &+ n
    }
}

struct Pair2 {
    var a: Node
    var b: Int
    // TRUE: b &* 5 &+ n, uses only self.b: `Arg[1] = Exploded` + dead piece.
    @inline(never)
    func onlyB(_ n: Int) -> Int {
        return b &* 5 &+ n
    }
}

public func drive(_ w: Int) -> Int {
    let n = Node(weight: w)
    let k = opaque()
    sink(n.plain(k))
    sink(n.ignoresSelf(k))
    sink(Wrap(node: n).viaField(k))
    sink(Pair2(a: n, b: w).onlyB(k))
    sink(n.total())
    sink(n.mixed(Double(k)))
    sink(n.two(k, w))
    sink((try? n.checked(k)) ?? -1)
    sink(Open().open(k))
    sink(Wrap(node: n).eaten(k))
    return n.scaled(k)
}
