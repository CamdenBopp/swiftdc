// Probe 4: closures emitted at a generic abstraction (formals by address, result through x8),
// and getters of frozen generic stdlib structs.
@_semantics("optimize.sil.specialize.generic.never")
@inline(never) public func apply<T, U>(_ x: T, _ f: (T) -> U) -> U { f(x) }
@_semantics("optimize.sil.specialize.generic.never")
@inline(never) public func apply2<T>(_ x: T, _ y: T, _ f: (T, T) -> Bool) -> Bool { f(x, y) }
@_semantics("optimize.sil.specialize.generic.never")
@inline(never) public func fold<T>(_ x: T, _ f: (inout T, Int) -> Void) -> T { var v = x; f(&v, 5); return v }

// The closure is `(Int) -> Int` in its name, and takes a pointer to its Int in x0 and writes its result through x8.
@inline(never) public func useClosure(_ k: Int, _ m: Int) -> Int { apply(k) { $0 &* 3 &+ m } }
// `(Int, Int) -> Bool`: two pointers, a Bool in w0.
@inline(never) public func useCmp(_ k: Int, _ m: Int) -> Bool { apply2(k, m) { $0 &+ 7 < $1 } }
// `(String) -> Int`: one pointer to the String, not its two words.
@inline(never) public func useStr(_ s: String, _ m: Int) -> Int { apply(s) { $0.utf8.count &+ m } }
// `(Double) -> Double`: a pointer in x0, not d0.
@inline(never) public func useDbl(_ d: Double, _ e: Double) -> Double { apply(d) { $0 * e + 1.5 } }
@inline(never) public func useFold(_ k: Int) -> Int { fold(k) { $0 &+= $1 &* 2 } }

// Getters of frozen generic structs: self direct, then the metadata.
@inline(never) public func getters(_ xs: [Int], _ d: [String: Int], _ s: Set<Int>, _ k: Int) -> Int {
    xs.count &+ d.count &+ s.count &+ (xs.isEmpty ? k : 3) &+ (d.keys.count)
}
