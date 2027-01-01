// s06 probe 2: a fold partner with no metadata record, and a body longer than TrivialBody looks at.
// True behaviour: caller(v) calls the free function hashStep twice; it never touches Widget or Scorer.
protocol Scorer { func score(_ x: Int) -> Int }
struct Widget: Scorer { func score(_ x: Int) -> Int { (x &* 31 &+ 7) ^ (x >> 3) } }
class Kennel { func other(_ x: Int) -> Int { (x &* 131 &+ 9) ^ (x >> 5) } }
@inline(never) func hashStep(_ x: Int) -> Int { (x &* 31 &+ 7) ^ (x >> 3) }
@inline(never) func mixStep(_ x: Int) -> Int { (x &* 131 &+ 9) ^ (x >> 5) }
@inline(never) public func caller(_ v: Int) -> Int { hashStep(v) &+ hashStep(v &+ 1) }
@inline(never) public func caller2(_ v: Int) -> Int { mixStep(v) &+ mixStep(v &+ 2) }
func use(_ s: any Scorer, _ k: Kennel) -> Int { s.score(3) + k.other(4) }
func make() -> (any Scorer, Kennel) { (Widget(), Kennel()) }
