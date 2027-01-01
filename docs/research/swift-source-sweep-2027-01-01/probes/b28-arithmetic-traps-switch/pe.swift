// Probe E: jump tables that LLVM cannot fold into lookup tables. Own code.
@inline(never) public func f0(_ x: Int) -> Int { print("zero", x); return 1 }
@inline(never) public func f1(_ x: Int) -> Int { print("one", x); return 2 }
@inline(never) public func f2(_ x: Int) -> Int { print("two", x); return 3 }
@inline(never) public func f3(_ x: Int) -> Int { print("three", x); return 4 }
@inline(never) public func f4(_ x: Int) -> Int { print("four", x); return 5 }
@inline(never) public func f5(_ x: Int) -> Int { print("five", x); return 6 }
@inline(never) public func f6(_ x: Int) -> Int { print("six", x); return 7 }
public enum Op { case add, sub, mul, div, neg, inc, dec }
@inline(never) public func intTable(_ x: Int, _ y: Int) -> Int {
  switch x {
  case 0: return f0(y)
  case 1: return f1(y) &+ 1
  case 2: return f2(y)
  case 3: return f3(y) &* 2
  case 4: return f4(y)
  case 5: return f5(y) &- 3
  case 6: return f6(y)
  default: return -1
  }
}
@inline(never) public func enumTable(_ o: Op, _ y: Int) -> Int {
  switch o {
  case .add: return f0(y)
  case .sub: return f1(y) &+ 1
  case .mul: return f2(y)
  case .div: return f3(y) &* 2
  case .neg: return f4(y)
  case .inc: return f5(y) &- 3
  case .dec: return f6(y)
  }
}
@inline(never) public func i32Table(_ x: Int32, _ y: Int) -> Int {
  switch x {
  case 10: return f0(y)
  case 11: return f1(y) &+ 1
  case 12: return f2(y)
  case 13: return f3(y) &* 2
  case 14: return f4(y)
  case 15: return f5(y) &- 3
  default: return f6(y)
  }
}
@inline(never) public func chk(_ a: Int, _ b: Int) -> Int { precondition(a < b); return a + b }
