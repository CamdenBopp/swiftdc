// Probe 4: the addressors live in another image (libB.dylib), so swiftdc
// has only the stub's name: no body to count reads in.
import B
public struct Acc {
    public var a: Int
    public var b: Int
    public mutating func pull(_ n: Int) {
        a = n &+ B.shared
        b = Cfg.level &+ Cfg.lazyLevel
        B.lazyShared = n
    }
}
public final class C {
    public var x = 0
    public init() {}
    public func poke(_ n: Int, _ m: Int) -> Int {
        x = Cfg.lazyLevel &+ n
        Cfg.level = m
        return x &+ B.shared
    }
}
public func free3(_ a: Int, _ b: Int, _ c: Int) -> Int {
    Cfg.level = a
    return Cfg.lazyLevel &+ b &+ c
}
