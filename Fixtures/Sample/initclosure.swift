// A closure in the initializer of a global of function type. The demangler
// names it with its owner after it, and the owner is a variable, printed
// with its type:
//     closure #1 (Swift.Int) -> Swift.Int in variable initialization expression of InitClosure.fnGlobal : (Swift.Int) -> Swift.Int
// At -Onone `callFn` calls the closure directly (`bl closure #1 …`).
// True behaviour: callFn(x) = x + 1, and fnGlobal's type is (Int) -> Int.
public let fnGlobal: (Int) -> Int = { $0 &+ 1 }
public func callFn(_ x: Int) -> Int { return fnGlobal(x) }
