// Passing Int64 to a generic over BinaryInteger at -Onone goes through a
// lazy protocol witness table accessor: it loads the cached table and, if
// it is zero, calls swift_getWitnessTable and stores the result. Either
// way it returns the table in x0 (`ldr x0, [sp, #8]; ret`). True
// behaviour: the accessor returns a value, so its return is not void.
@inline(never) public func twice<T: BinaryInteger>(_ x: T) -> T { x + x }
@inline(never) public func use(_ v: Int64) -> Int64 { twice(v) }
