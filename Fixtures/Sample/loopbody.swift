// Loops at -O whose state is in registers.
//
//   sumAll   s += x over an array: a checked add, whose overflow trap is a
//            second way out of the lap.
//   psum     vectorised: its partial sums are in q registers.
//   collatz  x and c both change on every lap, x by a choice.
//   tri      folded to a closed form by the optimizer: no loop.
//   mix      its counter is named by the pass for counters, which owns it.
public func sumAll(_ a: [Int]) -> Int { var s = 0; for x in a { s += x }; return s }
public func psum(_ p: UnsafePointer<Int>, _ n: Int) -> Int { var s = 0; var i = 0; while i < n { s &+= p[i]; i &+= 1 }; return s }
public func collatz(_ n: Int) -> Int { var x = n; var c = 0; while x != 1 { x = x & 1 == 0 ? x >> 1 : 3 &* x &+ 1; c &+= 1 }; return c }
public func tri(_ n: Int) -> Int { var s = 0; var i = 0; while i < n { s &+= i; i &+= 1 }; return s }
public func mix(_ n: Int) -> Int { var acc = 1; var i = 0; while i < n { acc = (acc &* 5) ^ i; i &+= 1 }; return acc }
