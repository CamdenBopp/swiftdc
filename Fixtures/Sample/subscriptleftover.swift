// A subscript setter is `(newValue, indices…) -> ()` with self in x20, so a
// call to it takes as many words as its value and its indices, and a later
// register is whatever the caller left. `setCell(g, i, v)` moves v to x0
// and leaves it in x2 as well (`mov x20, x0; mov x0, x2; bl setter`): x2 is
// not an argument.
public final class Grid {
    var cells: [Int] = [0, 0, 0, 0]
    // true: get returns cells[i]; set stores newValue at cells[i]
    public subscript(i: Int) -> Int {
        @inline(never) get { cells[i] }
        @inline(never) set { cells[i] = newValue }
    }
}

// true: calls the setter with v and i, and nothing else
public func setCell(_ g: Grid, _ i: Int, _ v: Int) { g[i] = v }

// true: calls the setter with 7 and i; k is not passed
public func setSeven(_ g: Grid, _ i: Int, _ k: Int) { g[i] = 7 }

public struct Row {
    var a = 0, b = 0
    // true: set stores newValue in a when i == 0, else in b
    public subscript(i: Int) -> Int {
        get { i == 0 ? a : b }
        @inline(never) set { if i == 0 { a = newValue } else { b = newValue } }
    }
}

// true: calls the mutating setter with v and i, self by address in x20
public func setRow(_ r: inout Row, _ i: Int, _ v: Int) { r[i] = v }

public struct Ref {
    let g: Grid
    // true: set stores newValue at g.cells[i]; self is not changed
    public subscript(i: Int) -> Int {
        get { g[i] }
        @inline(never) nonmutating set { g[i] = newValue }
    }
}

// true: calls the nonmutating setter with v, i and then self's one word, r
public func setRef(_ r: Ref, _ i: Int, _ v: Int) { r[i] = v }
