import CxxMember

// Swift calling C++ through C++ interop (cxxmember/cxxmember.h). A C++
// member function takes `this` as its first argument, in x0, and its
// formals after it; a static member and a free function take only their
// formals. None of them is Swift's self: nothing is in x20. The callees
// are Itanium-mangled symbols, `_ZNK7Counter4plusEl` for
// `Counter::plus(long) const`.
@inline(never) public func callMember(_ c: Counter, _ x: Int) -> Int { c.plus(x) }
@inline(never) public func callMutating(_ c: inout Counter, _ by: Int) { c.bump(by) }
@inline(never) public func callStatic(_ x: Int) -> Int { Counter.twice(x) }
@inline(never) public func callFree(_ x: Int) -> Int { freeTwice(x) }
