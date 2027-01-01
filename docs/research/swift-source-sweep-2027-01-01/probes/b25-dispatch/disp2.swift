// Probe 2: what a slot-named virtual call inherits from the base implementation,
// speculative devirtualization, requirement names from a conformance.
var sink = 0
class Shape {
    var n = 0
    // the abstract-method idiom: the base body never returns, an override does
    func area(_ x: Int) -> Int { fatalError("abstract") }
    func name() -> Int { return 7 }
    // self-dispatch through the abstract slot, then more work that must stay
    @inline(never) func describe(_ x: Int) -> Int { let a = area(x); sink &+= a; return a &+ name() }
    @inline(never) class func build(_ x: Int) -> Shape { fatalError("abstract") }
}
final class Circle: Shape {
    override func area(_ x: Int) -> Int { return x &* 3 }
    override func name() -> Int { return 8 }
    override class func build(_ x: Int) -> Shape { return Circle() }
}
final class Square: Shape {
    override func area(_ x: Int) -> Int { return x &* 4 }
}
// param dispatch through the abstract slot: for a Circle this returns 3x+1 and stores it
@inline(never) public func viaParam(_ x: Int) -> Int { return run(Circle(), x) }
@inline(never) func run(_ s: Shape, _ x: Int) -> Int { let a = s.area(x); sink &+= a; return a &+ 1 }
// speculative devirtualization candidate: name() has two implementations known module-wide
@inline(never) func pick(_ s: Shape) -> Int { return s.name() &+ 100 }
@inline(never) public func usePick() -> Int { return pick(Square()) &+ pick(Circle()) }
@inline(never) func made(_ t: Shape.Type, _ x: Int) -> Shape { return t.build(x) }
@inline(never) public func useMade() -> Int { return made(Circle.self, 1).n }

protocol Meter { func read(_ x: Int) -> Int; func reset(); static func unit() -> Int; var gain: Int { get set } }
struct Dial: Meter { var gain = 2
    func read(_ x: Int) -> Int { return x &* gain }
    func reset() { sink = 0 }
    static func unit() -> Int { return 5 } }
final class Gauge: Meter { var gain = 3
    func read(_ x: Int) -> Int { return x &+ gain }
    func reset() { sink = 1 }
    static func unit() -> Int { return 6 } }
@inline(never) func viaAny(_ m: any Meter, _ x: Int) -> Int { m.reset(); return m.read(x) &+ m.gain }
@inline(never) func viaGeneric<M: Meter>(_ m: M, _ x: Int) -> Int { m.reset(); return m.read(x) &+ M.unit() }
@inline(never) func viaMeta(_ t: any Meter.Type) -> Int { return t.unit() }
@inline(never) public func useMeters(_ x: Int) -> Int {
    return viaAny(Dial(), x) &+ viaAny(Gauge(), x) &+ viaGeneric(Dial(), x) &+ viaGeneric(Gauge(), x) &+ viaMeta(Dial.self)
}
