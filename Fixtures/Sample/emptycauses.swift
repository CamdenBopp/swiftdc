// Bodies the pseudocode views recover no statement for, each for its own
// reason. They printed one note, "no non-runtime calls (leaf / pure
// computation)", which is true of the first only.

public final class Node { public var next: Node?; public init() {} }

// One instruction, `ret`. True behaviour: nothing.
@inline(never) public func empty() {}

// Two `bl swift_release` and the frame around them. True behaviour: both
// owned arguments are released, which can run a deinit.
@_optimize(none) public func drop(_ a: __owned Node, _ b: __owned Node) {}

// The control: a value computed and returned is a statement.
@inline(never) public func compute(_ x: Int) -> Int { x &* 3 &+ 1 }
