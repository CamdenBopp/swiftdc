// An imported instance member whose receiver the call layout does not
// place (unplacedself.swift, -Onone).
//
// `at`: `a[i]` calls `Swift.Array.subscript.getter : (Int) -> A` with the
// index in x0, the array in x1 and Int's metadata in x2 (`mov x0, x1;
// ldr x1, [sp]`). The receiver is a real argument: unknown to the
// render, it is still there.
// `length`: `s.count` calls `String.count.getter` with the String's two
// words in x0 and x1, which are the receiver by position.
// `zeros`: `Array(repeating:count:)` is an initializer and has no receiver.
// `empty` and `twiceCount`: the member call is part of a returned
// expression and a bound result, which other paths render.
// `pick`: the member call is the tested condition, which the structured
// view spells itself.
// `flip`: `reverse()` takes nothing but its receiver, so the call has no
// other note.
// `viaBox`: a class method's receiver is the caller's parameter, moved to
// x20: a placed receiver.
public func at(_ a: [Int], _ i: Int) -> Int { a[i] }
public func swap(_ a: inout [Int], _ i: Int, _ j: Int) { a.swapAt(i, j) }
public func length(_ s: String) -> Int { s.count }
public func zeros(_ n: Int) -> [Int] { Array(repeating: 0, count: n) }
public func empty(_ a: [Int]) -> Bool { a.isEmpty }
public func twiceCount(_ a: [Int: Int]) -> Int { a.count &* 2 }
public final class Box {
    var v = 0
    @inline(never) public func bump(_ n: Int) -> Int { v &+= n; return v }
}
public func viaBox(_ b: Box) -> Int { b.bump(3) }
public func pick(_ a: [Int]) -> Int { if a.isEmpty { return 7 }; return 9 }
public func flip(_ a: inout [Int]) { a.reverse() }
