import Foundation
// @objc enum: discriminator is the raw value (CCompatibleEnumImplStrategy), not the declaration index.
@objc public enum Prio: Int { case low = 1, mid = 2, high = 0 }
@inline(never) public func isMid(_ p: Prio) -> Bool { p == .mid }       // true iff raw 2
@inline(never) public func isLow(_ p: Prio) -> Bool { p == .low }       // true iff raw 1
@inline(never) public func makeLow() -> Prio { .low }                  // returns 1
@inline(never) public func makeHigh() -> Prio { .high }                // returns 0
@inline(never) public func pick(_ b: Bool) -> Prio { b ? .low : .high } // 1 : 0
@inline(never) public func sink(_ p: Prio) { print(p.rawValue) }
@inline(never) public func callMid() { sink(.mid) }                    // passes 2
public struct Holder {
    public var n: Int; public var p: Prio
    @inline(never) public func isLow() -> Bool { p == .low }
    @inline(never) public mutating func setMid() { p = .mid }
}
@inline(never) public func sw(_ p: Prio) -> Int {
    switch p { case .low: return 11; case .mid: return 22; case .high: return 33 }
}
public enum PErr: Error { case a, b }
@objc public enum OErr: Int, Error { case first = 1, second = 2, zero = 0 }
@inline(never) public func thrower(_ b: Bool) throws(OErr) -> Int { if b { throw .first }; return 3 }
