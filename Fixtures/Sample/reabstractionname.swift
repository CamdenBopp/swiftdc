// C05-a repro. Lowering under test: a synchronous reabstraction thunk
// "(Int) -> Int" to "(in_guaranteed Int) -> (out Int)".
// TRUE behaviour of the thunk: x0 = address of the Int argument, x8 = result
// buffer, x20 = context { inner fn, inner ctx }; it loads *x0, calls the inner
// function with the Int in x0, stores the returned x0 to *x8.
// Fixtures/Sample/build.sh builds this at -Onone, -O and -Osize.

@inline(never)
public func use<T>(_ f: (T) -> T, _ x: T) -> T { f(x) }

@inline(never)
public func addSeven(_ x: Int) -> Int { x &+ 7 }

@inline(never)
public func callWithFunction(_ x: Int) -> Int { use(addSeven, x) }

@inline(never)
public func callWithClosure(_ x: Int, _ k: Int) -> Int { use({ $0 &* k }, x) }

@inline(never)
public func callWithParam(_ g: (Int) -> Int, _ x: Int) -> Int { use(g, x) }
