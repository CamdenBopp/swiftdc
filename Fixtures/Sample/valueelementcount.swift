// The count of a collection whose element is a struct or enum of the
// image (array-count-remainder and its dictionary and set twins).
// A struct or enum can never be a class, so the collection is native
// as it is for Int: countPoints is `ldr x8, [x0, #0x10]; add x0, x8, #1`
// and is points.count + 1. An Optional of the struct is an enum and a
// bound generic struct is a struct, and the signature's mangling says so:
// both are native too. A class element and a class-bound protocol
// existential may be bridged and are not proved this way.
public struct VEPoint: Hashable { public var x: Int; public var y: Int }
public enum VEKind: Hashable { case a, b, c }
public final class VENode {}
public protocol VEShape: AnyObject {}
public struct VEBox<T> { public var t: T }
public final class VEKey: Hashable {
    public static func == (a: VEKey, b: VEKey) -> Bool { a === b }
    public func hash(into hasher: inout Hasher) {}
}
@inline(never) public func countPoints(_ points: [VEPoint]) -> Int { points.count &+ 1 }
@inline(never) public func countKinds(_ kinds: [VEKind]) -> Int { kinds.count &+ 2 }
@inline(never) public func countByKind(_ d: [VEKey: VEPoint]) -> Int { d.count &+ 3 }
@inline(never) public func countKindSet(_ s: Set<VEKind>) -> Int { s.count &+ 4 }
@inline(never) public func countNodes(_ nodes: [VENode]) -> Int { nodes.count &+ 5 }
@inline(never) public func countShapes(_ shapes: [any VEShape]) -> Int { shapes.count &+ 6 }
@inline(never) public func countOptionalPoints(_ points: [VEPoint?]) -> Int { points.count &+ 7 }
@inline(never) public func countBoxes(_ boxes: [VEBox<Int>]) -> Int { boxes.count &+ 8 }
@inline(never) public func countNodeSet(_ s: Set<VEKey>) -> Int { s.count &+ 9 }
