// A subscript key path with an Int index gets compiler helpers: an index
// equality operator returning Bool (`==` on the captured indices) and a
// hash operator returning Int. Their manglings print no signature.
// True behaviour: the equality operator returns the Bool from Int's `==`
// witness, so its return is not void.
public struct Root {
    public var values: [Int] = [1, 2, 3]
    public init() {}
    public subscript(i: Int) -> Int { values[i] }
}
@inline(never) public func path(_ i: Int) -> KeyPath<Root, Int> { \Root.[i] }
