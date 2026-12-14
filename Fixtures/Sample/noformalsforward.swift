// A callee whose signature lists no formal, and whose body calls on with
// argument registers it never wrote. At -Osize `push` calls
// `Array<Int>._makeUniqueAndReserveCapacityIfNotUnique()` with its own
// two parameters still in x0 and x1, and `popLast` calls
// `Array<Int>._customRemoveLast()` with its parameter in x0. Each callee
// takes the array through x20 and nothing else: it reloads x0 before it
// calls anything, and what it calls reads registers the callee never set.
@inline(never) public func push(_ a: inout [Int], _ v: Int) { a.append(v) }
@inline(never) public func pushText(_ a: inout [String], _ v: String) { a.append(v) }
@inline(never) public func popLast(_ a: inout [Int]) -> Int { a.removeLast() }
@inline(never) public func popText(_ a: inout [String]) -> String { a.removeLast() }
