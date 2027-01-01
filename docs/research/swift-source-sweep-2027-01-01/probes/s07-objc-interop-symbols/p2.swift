import Foundation

@inline(never) func sink(_ x: Int) { print(x) }

// shared IMP candidates: identical @objc thunk bodies in unrelated classes
public class Alpha: NSObject {
    @objc func kind() -> Int { return 7 }
    @objc func alphaOnly(_ a: Int, _ b: Int) -> Int { return a &+ b }
}
public class Beta: NSObject {
    @objc func sort() -> Int { return 7 }
    @objc func other(_ x: Int) -> Int { return 7 }
    @objc func betaSum(_ a: Int, _ b: Int) -> Int { return a &+ b }
    @objc class func classSeven() -> Int { return 7 }
}

// super sends from classes whose runtime name is not _TtC<module><name>
public class Outer: NSObject {
    public class Nested: NSObject {
        public override func isEqual(_ o: Any?) -> Bool { sink(11); return super.isEqual(o) }
        public override var hash: Int { sink(12); return super.hash }
    }
}
private class Priv: NSObject {
    override func isEqual(_ o: Any?) -> Bool { sink(21); return super.isEqual(o) }
    override var hash: Int { sink(22); return super.hash }
}
@objc(P2Custom) public class Custom: NSObject {
    public override func isEqual(_ o: Any?) -> Bool { sink(31); return super.isEqual(o) }
    public override var hash: Int { sink(32); return super.hash }
}
public class Plain: NSObject {
    public override func isEqual(_ o: Any?) -> Bool { sink(41); return super.isEqual(o) }
    public override var hash: Int { sink(42); return super.hash }
    public override class func isSubclass(of c: AnyClass) -> Bool { sink(43); return super.isSubclass(of: c) }
    public override class func load2() { }
}
extension NSObject { @objc class func load2() {} }
public func makePriv() -> NSObject { return Priv() }

@objc public protocol Watcher { func seen(_ n: Int); @objc optional func extra(_ s: String, _ n: Int) -> String }
@objc public enum Mode: Int { case off, on, auto }

public class Holder: NSObject {
    @objc dynamic var level: Int = 1
    @objc dynamic func bump(_ by: Int, mode: Mode) -> Int { return level + by + mode.rawValue }
    @objc func run(_ b: @convention(block) (Int, Int) -> Int, seed: Int) -> Int { return b(seed, 5) }
    @objc func größe(_ n: Int) -> Int { return n &* 3 }
}
public func callDynamic(_ h: Holder, _ n: Int) -> Int { return h.bump(n, mode: .auto) + h.level }
public func castProto(_ o: AnyObject, _ n: Int) -> Bool {
    if let w = o as? Watcher { w.seen(n); return true }
    return false
}
public func isProto(_ o: AnyObject) -> Bool { return o is Watcher }
public func castClass(_ o: AnyObject) -> Int { return (o as? Holder)?.level ?? (o as? NSNumber)?.intValue ?? 0 }
public func unicodeSel(_ o: AnyObject) -> Int { return o.größe?(2) ?? 0 }
public func classRef() -> AnyClass { return NSString.self }
public func allocIt() -> NSObject { return NSMutableArray(capacity: 4) }
public func classMsg(_ s: String) -> Bool { return NSString.instancesRespond(to: #selector(NSString.appending(_:))) }
public func rect(_ v: NSValue) -> CGRect { return v.rectValue }
public func blockArg(_ h: Holder) -> Int { return h.run({ a, b in a &* b }, seed: 9) }
public func errBridge(_ p: String) -> Int {
    do { return try FileManager.default.contentsOfDirectory(atPath: p).count }
    catch let e as NSError { return e.code }
}
public func optSend(_ w: Watcher, _ s: String) -> String { return w.extra?(s, 3) ?? s }
