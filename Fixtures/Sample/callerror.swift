// Sprint E02-a: what a catch block does with the error a call threw.
//
// An untyped-throwing callee returns its error in x21 (swifterror), nil
// when it returned normally. After each call the caller tests x21, and the
// catch passes that register on. Each call's error is its own: the second
// catch below sees only providerTwo's.

import CallErrorKit

/// One throwing call: on a throw, note(error) and 100; else its result.
@inline(never) public func one(_ x: Int) -> Int {
    do { return try providerOne(x) } catch { note(error); return 100 }
}

/// Two throwing calls, each with its own catch. total starts at 0;
/// each call adds its result, or notes its own error and adds 100, 200.
@inline(never) public func both(_ x: Int) -> Int {
    var total = 0
    do { total &+= try providerOne(x) } catch { note(error); total &+= 100 }
    do { total &+= try providerTwo(x) } catch { note(error); total &+= 200 }
    return total
}

/// The first error is kept across the second call and noted after it:
/// nothing here may call it the second call's error.
@inline(never) public func kept(_ x: Int) -> Int {
    var first: (any Error)?
    do { _ = try providerOne(x) } catch { first = error }
    do { _ = try providerTwo(x) } catch { note(error) }
    if let first { note(first) }
    return plain(x)
}

/// Rethrows providerOne's error after noting it.
@inline(never) public func rethrown(_ x: Int) throws -> Int {
    do { return try providerOne(x) } catch { note(error); throw error }
}

/// A typed throw comes back in x0 with x21 only the flag: no error value.
@inline(never) public func typed(_ x: Int) -> Int {
    do { return try typedProvider(x) } catch { return error == .low ? 7 : 9 }
}
