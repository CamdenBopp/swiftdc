// A payload enum that is one word: its payload is one pointer-sized word
// and its tag lives in that word's spare bits or extra inhabitants, so
// the value lowers to one i64 and travels in one integer register. The
// formal after it is in the next one.
//
// The counter-shapes below are not one integer register and must stay
// unseeded: an extra tag byte makes two registers, and a one-case enum
// lowers as its payload, which may be a floating register.

public indirect enum Expr {
    case num(Int)
    case add(Expr, Expr)
    case neg(Expr)
}

// `lsr x8, x0, #62` reads the tag from the word in x0; k is x1.
// Returns k * 5 for .num, k for .add, k + 7 for .neg.
@inline(never) public func exprThen(_ e: Expr, _ k: Int) -> Int {
    switch e {
    case .num: return k &* 5
    case .add: return k
    case .neg: return k &+ 7
    }
}

public enum Chain {
    case end
    indirect case node(Int, Chain)
}

// One payload case, a box: .end is the null word. k is x1.
// Returns k * 3 for .end, k - 2 for .node.
@inline(never) public func chainThen(_ c: Chain, _ k: Int) -> Int {
    if case .end = c { return k &* 3 }
    return k &- 2
}

public enum Handle {
    case raw(UnsafeRawPointer)
    case none
}

// A pointer payload with .none in its null inhabitant: one word. k is x1.
// Returns k * 9 for .none, k + 1 for .raw.
@inline(never) public func handleThen(_ h: Handle, _ k: Int) -> Int {
    if case .none = h { return k &* 9 }
    return k &+ 1
}

public enum Wide {
    case signed(Int)
    case unsigned(UInt)
}

// Two full-word payloads leave no spare bit: the tag is a ninth byte,
// lowered { i64, i8 }, two registers. k is x2.
// Returns k * 11 for .signed, k + 4 for .unsigned.
@inline(never) public func wideThen(_ w: Wide, _ k: Int) -> Int {
    if case .signed = w { return k &* 11 }
    return k &+ 4
}

public enum Lone {
    case only(Double)
}

// A one-case enum lowers as its payload: the Double is d0 and k is x0.
// Returns k * 13.
@inline(never) public func loneThen(_ l: Lone, _ k: Int) -> Int {
    k &* 13
}

public indirect enum Tree<T> {
    case leaf(T)
    case node(Tree, Tree)
}

// A generic enum's formal is spelled with its arguments
// (`Tree<Swift.Int>`), which the image's descriptor name does not carry:
// nothing is seeded. k is x1 all the same.
// Returns k * 17.
@inline(never) public func treeThen(_ t: Tree<Int>, _ k: Int) -> Int {
    k &* 17
}

// Callers. Each passes the enum's one word and then the Int:
// exprThen(e, 7), chainThen(c, k + 1), and chainThen(.end, 4), where
// .end is the null word.
@inline(never) public func forwardExpr(_ e: Expr) -> Int { exprThen(e, 7) }
@inline(never) public func forwardChain(_ c: Chain, _ k: Int) -> Int { chainThen(c, k &+ 1) }
@inline(never) public func callEnd() -> Int { chainThen(.end, 4) }
