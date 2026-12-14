// A `yielding mutate` accessor of an open class is dispatched through
// the vtable, and its slot holds a coro function pointer record, not
// code (sprint 210, O07-c): { i32 code relative to the record, i32 frame
// size }. The caller sizes the frame from the record, then reaches the
// ramp by adding the first word back:
//
//   ldr x8, [x0]              <- isa
//   ldr x12, [x8, #0x98]      <- the slot: the record
//   ldr w8, [x12, #4]         <- frame size, for the alloca
//   ldrsw x8, [x12]; add x8, x8, x12
//   adrp x23, …; add x23, …   <- the allocator
//   blr x8                    <- Node.value.yielding_mutate
//
// True behaviour: bumpNode(_:) and Node.bumpSelf() add 5 to `value`
// through the class's yielding mutate accessor, whichever override the
// object has. pokeNode(_:) calls the ordinary method `poke` through a
// slot that holds code. Node.later() is async: its slot holds an async
// function pointer record, a different kind.
@inline(never) public func log(_ n: Int) { print(n) }

open class Node {
    var n = 1
    public init() {}
    open var value: Int {
        yielding borrow { yield n }
        yielding mutate { yield &n }
    }
    open func poke() { log(n) }
    open func later() async { log(n) }
}

extension Node {
    @inline(never) public func bumpSelf() { value &+= 5 }
    @inline(never) public func pokeSelf() { poke() }
    @inline(never) public func laterSelf() async { await later() }
}

@inline(never) public func bumpNode(_ node: Node) { node.value &+= 5 }
@inline(never) public func pokeNode(_ node: Node) { node.poke() }
