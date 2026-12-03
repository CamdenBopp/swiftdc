// A callee with no formals, called while the caller's own parameters are
// still in x0 and x1.
//
// push: `a.append(v)`. At -Osize the first call is to the specialization
// `Array<Int>._makeUniqueAndReserveCapacityIfNotUnique()`, which takes
// the array's address in x20 and nothing else. x0 and x1 at that call
// still hold push's a and v.
public func push(_ a: inout [Int], _ v: Int) { a.append(v) }
