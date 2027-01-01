// Probe 3: resilient-type globals (fixed buffer), tuple-pattern globals,
// empty globals, small typed stores, lazy var, simple readers.
import Foundation
@inline(never) public func make(_ s: Int) -> Int { return s &* 13 &+ 5 }

public var when = Date()                       // resilient type: fixed-size buffer global
public let (p, q) = (make(1), make(2))         // one token and one initializer for two globals
public var unit: () = ()                       // empty: no symbol, addressor returns undef
public struct Empty { public init() {} }
public var empty = Empty()
public var flag = false
public var opt: Int? = nil
public var ratio = 1.5
public enum Mode { case off, on, auto }
public var mode = Mode.off
public var count32: Int32 = 9
public var sideEffect: Int = { print("init"); return 27 }()
public let fnGlobal: (Int) -> Int = { $0 &+ 1 }

public final class Holder {
    public lazy var cached: Int = make(11)      // $__lazy_storage_$_cached: Int?
    public var plain = 0
    public init() {}
}

public func getFlag() -> Bool { return flag }
public func getOpt() -> Int? { return opt }
public func getRatio() -> Double { return ratio }
public func getCount32() -> Int32 { return count32 }
public func getP() -> Int { return p }
public func getQ() -> Int { return q }
public func getWhen() -> Date { return when }
public func setSmall() { flag = true; opt = nil; mode = .auto; count32 = 4; ratio = 2.5 }
public func setOpt(_ x: Int) { opt = x }
public func setWhen(_ d: Date) { when = d }
public func touchEmpty() { empty = Empty(); unit = () }
public func callFn(_ x: Int) -> Int { return fnGlobal(x) }
public func getSide() -> Int { return sideEffect }
public func isAuto() -> Bool { return mode == .auto }
