import Foundation

@objc public protocol P1Delegate: NSObjectProtocol {
    func required(_ n: Int) -> Int
    @objc optional func maybe(_ s: String) -> Bool
    @objc optional var hint: Int { get }
}

@inline(never) func sink(_ x: Int) { print(x) }
@inline(never) func sinkS(_ x: String) { print(x) }

public class Base: NSObject {
    @objc var count: Int = 3
    @objc var title: String = "t"
    var native: [Int] = []
    @objc weak var delegate: P1Delegate?
    @objc var flag: Bool = false

    @objc public override init() { super.init() }
    @objc public init(count: Int, title: String) {
        self.count = count; self.title = title
        super.init()
    }
    @objc func greet(_ name: String, times: Int) -> String {
        return name + String(times + count)
    }
    @objc func sum(_ items: [Int], flag: Bool) -> Int {
        return flag ? items.reduce(0, +) : count
    }
    @objc func scale(_ x: Double, by p: CGPoint, n: Int) -> Double {
        return x * p.x + Double(n)
    }
    @objc func risky(_ n: Int) throws -> String {
        if n < 0 { throw NSError(domain: "d", code: n) }
        return title
    }
    @objc func check(_ n: Int) throws {
        if n < 0 { throw NSError(domain: "d", code: n) }
    }
    @objc func each(_ body: (Int, String) -> Bool) -> Bool {
        return body(count, title)
    }
    @objc class func make(_ n: Int) -> Base { return Base(count: n, title: "m") }
    @objc override public var description: String { return super.description + title }
    @objc override public class func description() -> String { return super.description() + "!" }
    deinit { sink(count) }
}

public class Derived: Base {
    var extra: Int = 9
    override func greet(_ name: String, times: Int) -> String {
        return super.greet(name, times: times + extra)
    }
    @objc public override init(count: Int, title: String) {
        super.init(count: count + 1, title: title)
    }
    public override class func make(_ n: Int) -> Base { return super.make(n + 2) }
}

extension Base {
    @objc func extra1(_ n: Int) -> Int { return n + count }
    @objc class func extraClass() -> Int { return 4 }
    @objc var computed: Int { return count * 2 }
}
extension Base {
    @objc func extra2(_ n: Int, _ m: Int) -> Int { return n - m }
}

extension NSString {
    @objc func p1Length(_ n: Int) -> Int { return self.length + n }
    @objc open override func mutableCopy() -> Any { return super.mutableCopy() }
}

public func callOptional(_ d: P1Delegate, _ s: String) -> Bool {
    if let r = d.maybe?(s) { return r }
    return d.hint.map { $0 > 2 } ?? false
}
public func callRequired(_ d: P1Delegate, _ n: Int) -> Int { return d.required(n + 1) }

public func useSelector(_ o: NSObject) -> Bool {
    return o.responds(to: #selector(Base.greet(_:times:)))
}
public func performIt(_ o: NSObject) {
    _ = o.perform(#selector(Base.extra1(_:)), with: nil)
}
public func passBlock(_ a: NSArray, _ k: Int) -> Int {
    var total = 0
    a.enumerateObjects { obj, idx, stop in
        total += idx + k
        if idx > 5 { stop.pointee = true }
    }
    return total
}
public func sortIt(_ a: NSArray, _ bias: Int) -> [Any] {
    return a.sortedArray(comparator: { l, r in
        bias > 0 ? .orderedAscending : .orderedDescending })
}
public func bridgeStr(_ s: NSString, _ t: String) -> String {
    return s.appending(t)
}
public func dynGet(_ b: Base) -> Int { return b.count + b.computed }
public func kvc(_ b: Base) -> Any? { return b.value(forKey: "count") }
public func anyObj(_ o: AnyObject) -> Int { return o.extra1?(4) ?? 0 }

@objc(P1Renamed) public class Renamed: NSObject {
    @objc(doThing:with:) func thing(_ a: Int, _ b: Int) -> Int { return a ^ b }
    public class Inner: NSObject { @objc func innerM() -> Int { return 1 } }
}
private class Hidden: NSObject { @objc func hiddenM() -> Int { return 2 } }
public func makeHidden() -> NSObject { return Hidden() }
public class Gen<T>: NSObject { var v: T?; @objc func genM() -> Int { return 3 } }
