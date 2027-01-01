// Probe 2: same-named one-time initializers, @objc async closures, async dispatch
// thunks, local generic functions, closures in init/deinit/observers. Written for the s05 review.
import Foundation

@inline(never) public func sink2(_ x: Int) { print(x) }
@inline(never) public func run2(_ f: () -> Int) -> Int { f() }
@inline(never) public func work2(_ x: Int) async -> Int { await Task.yield(); return x &+ 1 }

public final class Alpha { public static let shared: Alpha = { sink2(100); return Alpha() }(); var a = 1 }
public final class Beta { public static let shared: Beta = { sink2(200); return Beta() }(); var b = 2 }
public func both() -> Int { Alpha.shared.a &+ Beta.shared.b }

open class Service: NSObject {
    var n = 0 { didSet { sink2(run2 { n &+ oldValue }) } }
    public override init() { super.init(); n = run2 { 7 } }
    deinit { sink2(run2 { n }) }
    open func fetch(_ x: Int) async -> Int { await work2(x) &+ n }
    @objc public func refresh(_ x: Int) async -> Int { await work2(x) &+ 1 }
    public subscript(i: Int) -> Int { run2 { i &+ n } }
}
public func callFetch(_ s: Service) async -> Int { await s.fetch(3) }

public func generics<T: CustomStringConvertible>(_ t: T, _ k: Int) -> Int {
    func pick<U>(_ u: U, _ v: T) -> Int { "\(u)\(v)".count &+ k }
    var total: Int { k &* 2 }
    return pick(1, t) &+ total
}
public func opaque() -> some CustomStringConvertible { 5 }
public func localTypes(_ k: Int) -> Int {
    struct Inner { var z: Int; struct Deeper { var w: Int; func m() -> Int { w } } }
    return Inner.Deeper(w: Inner(z: k).z).m()
}
