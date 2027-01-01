// Probe D: switch lowering over integers, enums, strings. Own code.
@inline(never) public func sink(_ x: Int) { print(x) }
public enum Color: Int { case red = 0, green, blue, cyan, magenta, yellow, black, white }
public enum Sparse: Int { case a = 3, b = 17, c = 400, d = -2 }
public enum Cmd: String { case start, stop, pause, resume, reset }
public enum Pay { case none; case one(Int); case two(Int, Int); case name(String); case flag(Bool) }
public enum Dir { case n, e, s, w }
@inline(never) public func denseInt(_ x: Int) -> Int {
  switch x { case 0: sink(10); return 1; case 1: sink(20); return 7; case 2: sink(30); return 9; case 3: sink(44); return 2; case 4: sink(51); return 5; case 5: sink(66); return 3; default: return -1 } }
@inline(never) public func denseLookup(_ x: Int) -> Int {
  switch x { case 0: return 11; case 1: return 7; case 2: return 93; case 3: return 2; case 4: return 58; case 5: return 31; default: return -1 } }
@inline(never) public func sparseInt(_ x: Int) -> Int {
  switch x { case 1: return 5; case 100: return 6; case 10000: return 7; case -5: return 8; default: return 0 } }
@inline(never) public func rangeInt(_ x: Int) -> Int {
  switch x { case ..<0: return -1; case 0..<10: return 1; case 10...99: return 2; default: return 3 } }
@inline(never) public func bitSet(_ x: Int) -> Bool {
  switch x { case 1, 3, 4, 9, 12, 17, 30: return true; default: return false } }
@inline(never) public func enumDense(_ c: Color) -> Int {
  switch c { case .red: sink(1); return 3; case .green: sink(2); return 1; case .blue: sink(3); return 4; case .cyan: sink(4); return 1; case .magenta: sink(5); return 5; case .yellow: sink(6); return 9; case .black: sink(7); return 2; case .white: sink(8); return 6 } }
@inline(never) public func enumLookup(_ c: Color) -> Int {
  switch c { case .red: return 31; case .green: return 14; case .blue: return 15; case .cyan: return 92; case .magenta: return 65; case .yellow: return 35; case .black: return 89; case .white: return 79 } }
@inline(never) public func enumSet(_ c: Color) -> Bool {
  switch c { case .red, .cyan, .black: return true; default: return false } }
@inline(never) public func rawInit(_ x: Int) -> Sparse? { Sparse(rawValue: x) }
@inline(never) public func rawGet(_ s: Sparse) -> Int { s.rawValue }
@inline(never) public func colorInit(_ x: Int) -> Color? { Color(rawValue: x) }
@inline(never) public func cmdInit(_ s: String) -> Cmd? { Cmd(rawValue: s) }
@inline(never) public func cmdRaw(_ c: Cmd) -> String { c.rawValue }
@inline(never) public func strSwitch(_ s: String) -> Int {
  switch s { case "alpha": return 1; case "beta": return 2; case "gamma": return 3; default: return 0 } }
@inline(never) public func paySwitch(_ p: Pay) -> Int {
  switch p { case .none: return 0; case .one(let a): return a; case .two(let a, let b): return a &+ b; case .name(let s): return s.count; case .flag(let f): return f ? 1 : 2 } }
@inline(never) public func tupleSwitch(_ a: Dir, _ b: Dir) -> Int {
  switch (a, b) { case (.n, .n): return 1; case (.n, .e): return 2; case (.s, _): return 3; case (_, .w): return 4; default: return 5 } }
@inline(never) public func optSwitch(_ d: Dir?) -> Int {
  switch d { case .none: return -1; case .some(.n): return 0; case .some(.e): return 1; case .some(.s): return 2; case .some(.w): return 3 } }
@inline(never) public func whereSwitch(_ x: Int, _ y: Int) -> Int {
  switch x { case let v where v > y: return 1; case 5: return 2; case 6...: return 3; default: return 4 } }
@inline(never) public func charSwitch(_ c: UInt8) -> Int {
  switch c { case UInt8(ascii: "a")...UInt8(ascii: "z"): return 1; case UInt8(ascii: "0")...UInt8(ascii: "9"): return 2; case 32, 9, 10, 13: return 3; default: return 0 } }
@inline(never) public func dirName(_ d: Dir) -> String {
  switch d { case .n: return "north"; case .e: return "east"; case .s: return "south"; case .w: return "west" } }
@inline(never) public func u8Dense(_ x: UInt8) -> Int {
  switch x { case 0: sink(1); return 4; case 1: sink(2); return 8; case 2: sink(3); return 15; case 3: sink(4); return 16; case 4: sink(5); return 23; case 5: sink(6); return 42; default: sink(0); return 0 } }
