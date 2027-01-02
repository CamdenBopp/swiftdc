// Witness calls named by the requirement's index and kind, whose formals
// travel where the general registers before Self's metadata do not show.
// The image has no method descriptor symbols (no library evolution), so
// each call is `WitnessOpen.Gauge requirement N (kind) witness for X`.
// A witness takes its formals, then Self's metadata and witness table,
// with `self` (or the Self metatype) in x20; a Double formal is in d0.
//
//   gSub     `t[d]`        requirement 0 (getter): a subscript getter, d in d0
//   gLevel   `t.level`     requirement 1 (getter): a property getter, no formal
//   gMake    `T.make(d)`   requirement 2 (method, static): d in d0
//   gPair    `T.pair(a,b)` requirement 3 (method, static): a in x0, b in x1
//   gInit    `T(scale: d)` requirement 4 (init, static): d in d0
//   eScaled  `e.scaled(d)` requirement 5 (method) on `any Gauge`: d in d0,
//            `[e + 0x18]` and `[e + 0x20]` (metadata, table) in x0 and x1
//   eLabel   `e.label(s)`  requirement 6 (method): s in x0 and x1, the
//            metadata and table in x2 and x3
//   eSum     `e.sum(a,b)`  requirement 7 (method): a in x0, b in x1
//   eSub     `e[d]`        requirement 0 (getter): d in d0
//   cSub     `c[d]`        WitnessOpen.Dial requirement 0 (getter) on a
//            class-bound existential: d in d0, swift_getObjectType(c) and
//            c's table in x0 and x1
//
// No list here is proven complete: a kind says nothing of a formal in a
// floating-point register, and a getter may be a subscript's.
public protocol Gauge {
    subscript(at: Double) -> Int { get }
    var level: Int { get }
    static func make(_ d: Double) -> Int
    static func pair(_ a: Int, _ b: Int) -> Int
    init(scale: Double)
    func scaled(_ d: Double) -> Int
    func label(_ s: String) -> Int
    func sum(_ a: Int, _ b: Int) -> Int
}
public protocol Dial: AnyObject {
    subscript(at: Double) -> Int { get }
}

@inline(never) public func gSub<T: Gauge>(_ t: T, _ d: Double) -> Int { t[d] }
@inline(never) public func gLevel<T: Gauge>(_ t: T) -> Int { t.level }
@inline(never) public func gMake<T: Gauge>(_ t: T.Type, _ d: Double) -> Int { T.make(d) }
@inline(never) public func gPair<T: Gauge>(_ t: T.Type, _ a: Int, _ b: Int) -> Int { T.pair(a, b) }
@inline(never) public func gInit<T: Gauge>(_ d: Double) -> T { T(scale: d) }

@inline(never) public func eScaled(_ e: any Gauge, _ d: Double) -> Int { e.scaled(d) }
@inline(never) public func eLabel(_ e: any Gauge, _ s: String) -> Int { e.label(s) }
@inline(never) public func eSum(_ e: any Gauge, _ a: Int, _ b: Int) -> Int { e.sum(a, b) }
@inline(never) public func eSub(_ e: any Gauge, _ d: Double) -> Int { e[d] }

@inline(never) public func cSub(_ c: any Dial, _ d: Double) -> Int { c[d] }
