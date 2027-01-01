// Probe 2, module B: globals another module reaches through addressors.
@inline(never) public func make(_ s: Int) -> Int { return s &* 17 &+ 1 }
public var shared = 0
public var lazyShared = make(2)
public struct Cfg {
    public static var level = 3
    public static var lazyLevel = make(4)
}
