// s06 probe 1: every record kind that points at code. Own code, not from any app.
public protocol Shape { associatedtype Unit: Measure; var area: Double { get }; func scaled(_ k: Double) -> Self; static var sides: Int { get }; init(unit: Unit) ; func describe() async -> String }
public protocol Measure { var factor: Double { get } }
protocol Named: Measure { var name: String { get set } ; func greet() -> String }
extension Named { func greet() -> String { "hi " + name } }
struct Meter: Measure { var factor: Double { 1 } }
struct Inch: Named { var name = "inch"; var factor: Double { 0.0254 } }

struct Square: Shape, Hashable, CustomStringConvertible {
    var side: Double; var tag: String
    var area: Double { side * side }
    func scaled(_ k: Double) -> Square { Square(side: side * k, tag: tag) }
    static var sides: Int { 4 }
    init(unit: Meter) { side = unit.factor; tag = "m" }
    init(side: Double, tag: String) { self.side = side; self.tag = tag }
    func describe() async -> String { tag }
    var description: String { "sq(\(side))" }
    func perimeter() -> Double { side * 4 }   // no record
}
enum Blob: Shape { case dot, ring(String), disc(Square)
    var area: Double { switch self { case .dot: 0; case .ring(let s): Double(s.count); case .disc(let q): q.area } }
    func scaled(_ k: Double) -> Blob { self }
    static var sides: Int { 0 }
    init(unit: Inch) { self = .ring(unit.name) }
    func describe() async -> String { "blob" }
}
class Animal { var name: String; var legs = 4
    init(name: String) { self.name = name }
    func speak() -> String { name }
    func run(_ n: Int) -> Int { n * legs }
    var loud: String { get { name + "!" } set { name = newValue } }
    class func make() -> Animal { Animal(name: "x") }
    func sleep() async -> Int { legs }
    deinit { print("bye", name) }
}
final class Dog: Animal, Named, Shape {
    var factor: Double { 2 }
    override func speak() -> String { "woof" }
    override var loud: String { get { "WOOF" } set { } }
    override func sleep() async -> Int { 1 }
    var area: Double { 1 }
    func scaled(_ k: Double) -> Dog { self }
    static var sides: Int { 1 }
    init(unit: Meter) { super.init(name: "dog") }
    func describe() async -> String { "dog" }
    func fetch() -> Int { 7 }
}
struct Pair<A, B> { var a: A; var b: B; func swap() -> Pair<B, A> { Pair<B, A>(a: b, b: a) } }
extension Pair: Measure where A: Measure, B: Measure { var factor: Double { a.factor + b.factor } }
extension Pair: Equatable where A: Equatable, B: Equatable {}
class Box<T> { var value: T; init(_ v: T) { value = v }; func get() -> T { value }; deinit { print("box") } }
enum Tree<T> { case leaf(T); indirect case node(Tree<T>, Tree<T>) }
struct Reflecting { var m: Mirror; var s: String }      // non-frozen stdlib field: singleton metadata init
final class Holder { var m: Mirror; var k = 1; init(m: Mirror) { self.m = m } }
struct Seq: Sequence, IteratorProtocol { var n: Int; mutating func next() -> Int? { n -= 1; return n < 0 ? nil : n } }
struct Coded: Codable { var id: Int; var title: String }
struct Matrix { var cells: [Int]; subscript(i: Int) -> Int { get { cells[i] } set { cells[i] = newValue } }
    var total: Int { cells.reduce(0, +) } }
func paths() -> [AnyKeyPath] { [\Square.side, \Square.area, \Animal.loud, \Matrix.[3], \Matrix.total, \Dog.name] }
func pathIndexed(_ i: Int) -> WritableKeyPath<Matrix, Int> { \Matrix.[i] }
let table: [String: Int] = ["a": 1, "b": 2]
var counter = paths().count
func makeAdder(_ base: Int, _ label: String) -> (Int) -> String { var total = base; return { x in total += x; return label + String(total) } }
func defaults(_ a: Int = 41 + counter, _ s: String = "d") -> Int { a + s.count }
dynamic func original(_ x: Int) -> Int { x + 1 }
@_dynamicReplacement(for: original(_:)) func replacement(_ x: Int) -> Int { x + 2 }
func opaque() -> some Shape { Square(side: 2, tag: "o") }
actor Ledger { var sum = 0; func add(_ n: Int) -> Int { sum += n; return sum } }
func useAll() async -> String {
    let d = Dog(unit: Meter()); let b = Box(Pair(a: Meter(), b: Inch()))
    let t = Tree.node(.leaf(Square(side: 1, tag: "t")), .leaf(Square(side: 2, tag: "u")))
    let r = Reflecting(m: Mirror(reflecting: d), s: "r"); let h = Holder(m: r.m)
    var s = 0; for x in Seq(n: 3) { s += x }
    let f = makeAdder(1, "n"); let l = Ledger()
    let n = await l.add(defaults()) + original(1) + replacement(2) + h.k + table.count
    return await d.describe() + f(s) + "\(b.get().factor) \(t) \(n) \(Inch().greet()) \(opaque().area) \(Blob.dot.area) \(d.fetch())"
}
