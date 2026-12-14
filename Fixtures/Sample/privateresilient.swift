// A resilient struct whose module shows no other sign of library evolution
// (sprint #159, G06-b). Payload's stored properties are private, and the
// module has no public enum, class or protocol, so it defines no enum-case
// descriptor, dispatch thunk or stored-property descriptor. Built with
// -enable-library-evolution, Payload is passed by address: one pointer in
// x0, and the Int after it in x1. Only the value witness table differs from
// a plain build: Swift 6.4 sets the addressable-for-dependencies flag
// (0x02000000) in a resilient type's table.
// TRUE: use returns n * 5 (x1 * 5); useSum returns a + b + c + n, the fields
// read through the pointer in x0. Built plain, Payload is three words in
// x0..x2 and n is in x3.
public struct Payload {
    private var a: Int
    private var b: Int
    private var c: Int
    public init(_ x: Int) { a = x; b = x &+ 1; c = x &+ 2 }
    public var sum: Int { a &+ b &+ c }
}

public func use(_ p: Payload, _ n: Int) -> Int { n &* 5 }

public func useSum(_ p: Payload, _ n: Int) -> Int { p.sum &+ n }
