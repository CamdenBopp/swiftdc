// Probe 6: macro-generated members (@Observable), a hand-written init accessor,
// a property wrapper. My own reduction.
import Observation

@Observable public final class Model {
    public var count: Int = 0
    public var name: String = "m"
    public init() {}
    @inline(never) public func bump(_ k: Int) { count &+= k }
}

public struct Angle {
    var radiansStore: Int
    // init accessor: takes the new value and the address of the storage it initializes
    public var degrees: Int {
        @storageRestrictions(initializes: radiansStore)
        init(newValue) { radiansStore = newValue &* 2 }
        get { radiansStore / 2 }
        set { radiansStore = newValue &* 2 }
    }
    @inline(never) public init(degrees d: Int) { self.degrees = d }
}

@propertyWrapper public struct Clamped {
    var v: Int
    public var wrappedValue: Int { get { v } set { v = newValue > 9 ? 9 : newValue } }
    public var projectedValue: Int { v &* 100 }
    public init(wrappedValue: Int) { v = wrappedValue > 9 ? 9 : wrappedValue }
}
public struct Dial {
    @Clamped public var level: Int = 3
    @inline(never) public mutating func turn(_ k: Int) -> Int { level = k; return $level }
}

@inline(never) public func use(_ m: Model, _ k: Int) -> Int {
    m.bump(k)
    m.count = 5
    var d = Dial()
    return m.count &+ Angle(degrees: k).degrees &+ d.turn(k)
}
