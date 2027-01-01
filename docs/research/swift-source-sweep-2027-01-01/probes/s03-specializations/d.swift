// Probe D: specializations whose clause swiftdc does not prove. True behaviour in comments.
public protocol Holder { associatedtype Item; var item: Item { get }; var count: Int { get } }
public struct IntHolder: Holder { public var item: Int; public var count: Int }
public struct Two { var a: Int; var b: Int }

// Same-type requirement. scaled<IntHolder>: h.item in x0, h.count in x1, n in x2.
// returns h.item * n - h.count
@inline(never) func scaled<H: Holder>(_ h: H, _ n: Int) -> Int where H.Item == Int { h.item &* n &- h.count }

public struct Box<T> {
  var v: T; var k: Int
  // Box<Int>.limit: x0 = buffer for the T element, x1 = a, x2 = b, x3 = self.v, x4 = self.k.
  // result.0 = v; result.1 = a > 10 ? a - b : k
  @inline(never) func limit(_ a: Int, _ b: Int) -> (T, Int) { (v, a > 10 ? a &- b : k) }
  // Box<Two>.weigh: self is four words direct; a in x0, b in x1. returns a*3 - b + k
  @inline(never) func weigh(_ a: Int, _ b: Int) -> Int { a &* 3 &- b &+ k }
}

extension Holder {
  // both<IntHolder>: x0 = buffer for Self, x1 = a, x2 = b, x3/x4 = self.
  // result.0 = self; result.1 = a > 10 ? a - b : count
  @inline(never) func both(_ a: Int, _ b: Int) -> (Self, Int) { (self, a > 10 ? a &- b : count) }
  // itemAnd<IntHolder>: x0 = buffer for Item, x1 = a, x2/x3 self. result.1 = a + count
  @inline(never) func itemAnd(_ a: Int) -> (Item, Int) { (item, a &+ count) }
}

public func driveD(_ h: IntHolder, _ n: Int, _ m: Int) -> Int {
  let s = scaled(h, n)
  let b = Box(v: n, k: m)
  let t = b.limit(n, m)
  let u = h.both(m, n)
  let w = h.itemAnd(m)
  let bb = Box(v: Two(a: n, b: m), k: 7)
  return s &+ t.0 &+ t.1 &+ u.0.count &+ u.1 &+ w.0 &+ w.1 &+ bb.weigh(n, m)
}
