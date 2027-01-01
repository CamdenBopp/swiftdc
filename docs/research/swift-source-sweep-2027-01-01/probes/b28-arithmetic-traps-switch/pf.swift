// Probe F: switches wide enough for a jump table at -O (arm64 needs 13 entries). Own code.
@inline(never) public func g0(_ x: Int) -> Int { print("g0", x); return 1 }
@inline(never) public func g1(_ x: Int) -> Int { print("g1", x); return 4 }
@inline(never) public func g2(_ x: Int) -> Int { print("g2", x); return 7 }
@inline(never) public func g3(_ x: Int) -> Int { print("g3", x); return 10 }
@inline(never) public func g4(_ x: Int) -> Int { print("g4", x); return 13 }
@inline(never) public func g5(_ x: Int) -> Int { print("g5", x); return 16 }
@inline(never) public func g6(_ x: Int) -> Int { print("g6", x); return 19 }
@inline(never) public func g7(_ x: Int) -> Int { print("g7", x); return 22 }
@inline(never) public func g8(_ x: Int) -> Int { print("g8", x); return 25 }
@inline(never) public func g9(_ x: Int) -> Int { print("g9", x); return 28 }
@inline(never) public func g10(_ x: Int) -> Int { print("g10", x); return 31 }
@inline(never) public func g11(_ x: Int) -> Int { print("g11", x); return 34 }
@inline(never) public func g12(_ x: Int) -> Int { print("g12", x); return 37 }
@inline(never) public func g13(_ x: Int) -> Int { print("g13", x); return 40 }
@inline(never) public func g14(_ x: Int) -> Int { print("g14", x); return 43 }
public enum Big { case c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14 }
@inline(never) public func bigInt(_ x: Int, _ y: Int) -> Int {
  switch x {
  case 0: return g0(y) &+ 0
  case 1: return g1(y) &+ 1
  case 2: return g2(y) &+ 2
  case 3: return g3(y) &+ 3
  case 4: return g4(y) &+ 4
  case 5: return g5(y) &+ 5
  case 6: return g6(y) &+ 6
  case 7: return g7(y) &+ 7
  case 8: return g8(y) &+ 8
  case 9: return g9(y) &+ 9
  case 10: return g10(y) &+ 10
  case 11: return g11(y) &+ 11
  case 12: return g12(y) &+ 12
  case 13: return g13(y) &+ 13
  case 14: return g14(y) &+ 14
  default: return -1
  }
}
@inline(never) public func bigEnum(_ e: Big, _ y: Int) -> Int {
  switch e {
  case .c0: return g0(y) &+ 0
  case .c1: return g1(y) &+ 1
  case .c2: return g2(y) &+ 2
  case .c3: return g3(y) &+ 3
  case .c4: return g4(y) &+ 4
  case .c5: return g5(y) &+ 5
  case .c6: return g6(y) &+ 6
  case .c7: return g7(y) &+ 7
  case .c8: return g8(y) &+ 8
  case .c9: return g9(y) &+ 9
  case .c10: return g10(y) &+ 10
  case .c11: return g11(y) &+ 11
  case .c12: return g12(y) &+ 12
  case .c13: return g13(y) &+ 13
  case .c14: return g14(y) &+ 14
  }
}
@inline(never) public func bigU8(_ x: UInt8, _ y: Int) -> Int {
  switch x {
  case 40: return g0(y) &+ 0
  case 41: return g1(y) &+ 1
  case 42: return g2(y) &+ 2
  case 43: return g3(y) &+ 3
  case 44: return g4(y) &+ 4
  case 45: return g5(y) &+ 5
  case 46: return g6(y) &+ 6
  case 47: return g7(y) &+ 7
  case 48: return g8(y) &+ 8
  case 49: return g9(y) &+ 9
  case 50: return g10(y) &+ 10
  case 51: return g11(y) &+ 11
  case 52: return g12(y) &+ 12
  case 53: return g13(y) &+ 13
  case 54: return g14(y) &+ 14
  default: return -1
  }
}
