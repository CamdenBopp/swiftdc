// Awaits of leaf async functions at -O: each caller's chain fills a child
// context with `swift_task_alloc` and `stp x22, x8, [x0]`, and keeps its own
// context in the async frame record (`str x22, [sp, #N]`, later
// `stur x8, [x29, #-8]` in the resume funclet). None of these hands the
// caller's context to code that writes it: a leaf child reads only its own
// slots, and the frame record word is read back only into x22. The chains
// carry their slots with no escape decline.
@inline(never) public func sink() async {}
@inline(never) public func leafVal(_ x: Int) async -> Int { x &* 3 }
public func carry(_ x: Int) async -> Int { let a = await leafVal(x); await sink(); return a &+ 1 }
public func hopFirst(_ x: Int) async -> Int { let y = x &* 7; await sink(); return y &+ x }
public func pair(_ x: Int, _ y: Int) async -> Int { await sink(); return x &+ y }
@concurrent public func conc(_ x: Int) async -> Int { await sink(); return x &+ 2 }
