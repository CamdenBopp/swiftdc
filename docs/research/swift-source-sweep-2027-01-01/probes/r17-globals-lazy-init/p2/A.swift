// Probe 2, module A: methods with a live self (x20 / x0) calling global and
// static addressors, which take no parameters and no self
// (TypeLowering.cpp getGlobalAccessorType: () -> RawPointer).
import B
private var hidden = make(7)
public struct Acc {
    public var a: Int
    public var b: Int
    public mutating func pull(_ n: Int) {
        a = n &+ B.shared
        b = Cfg.level &+ Cfg.lazyLevel
        B.lazyShared = n
    }
    public mutating func viaPrivate(_ n: Int) {
        a = hidden &+ n
        hidden = b
    }
}
public final class C {
    public var x = 0
    public init() {}
    public func poke(_ n: Int) {
        x = Cfg.lazyLevel &+ n
        Cfg.level = n
        B.shared = x
    }
}
