// Probe G: built with -Xfrontend -trap-function -Xfrontend my_trap, so a failed check calls a function instead of brk. Own code.
@_cdecl("my_trap") public func myTrap() { print("trap") }
@inline(never) public func mark(_ x: Int) { print(x) }
@inline(never) public func addT(_ a: Int, _ b: Int) -> Int { a + b }
@inline(never) public func idxT(_ xs: [Int], _ i: Int) -> Int { xs[i] }
@inline(never) public func two(_ a: Int, _ b: Int) -> Int { if a > 5 { mark(a + b) } else { mark(a - b) }; return a }
@inline(never) public func unwrapT(_ a: Int?) -> Int { a! }
