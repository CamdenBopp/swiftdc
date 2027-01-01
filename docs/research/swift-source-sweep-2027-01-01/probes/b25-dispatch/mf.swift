// Probe 7: identical method bodies folded to one address, then named through a vtable slot.
// True behaviour: go() calls slot b then slot a; run() calls slot b then slot d.
var sink = 0
class Hooks {
    init() {}
    func a() {}                       // identical empty bodies
    func b() {}
    func c() -> Int { return 7 }      // identical constant bodies
    func d() -> Int { return 7 }
    @inline(never) func go() { b(); a(); sink &+= d() }
}
final class Sub: Hooks {
    override func b() { sink &+= 1 }  // overrides b and d only
    override func d() -> Int { return 9 }
}
final class Sub2: Hooks {
    override func a() { sink &+= 2 }
    override func c() -> Int { return 8 }
}
@inline(never) func run(_ h: Hooks) { h.b(); sink &+= h.d() }
@inline(never) func run2(_ h: Hooks) { h.a(); sink &+= h.c() }
@inline(never) public func entry(_ x: Int) -> Int {
    let h: Hooks = x > 0 ? Sub() : Sub2()
    run(h); run2(h); h.go(); return sink
}
