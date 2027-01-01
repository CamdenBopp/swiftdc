// Probe 6: a witness-table call of a getter, a setter and a modify requirement.
public protocol Tally { var n: Int { get set } }
// Truth: requirement 0 (getter) witness for A
@inline(never) public func peek<T: Tally>(_ t: T) -> Int { t.n &+ 1 }
// Truth: requirement 1 (setter) witness for A
@inline(never) public func put<T: Tally>(_ t: inout T) { t.n = 7 }
// Truth: requirement 2 (modify) witness for A, then its continuation with abort false
@inline(never) public func bump<T: Tally>(_ t: inout T) { t.n &+= 11 }
