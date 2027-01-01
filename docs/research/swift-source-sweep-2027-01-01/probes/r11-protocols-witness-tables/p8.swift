// Probe 8: a witness whose body the compiler or linker folds with a function no metadata names.
// Stripped, the witness table is the only thing that names the address.
protocol Hidden { func h0() -> Int; func h1(_ x: Int) -> Int }
struct HS: Hidden {
    @inline(never) func h0() -> Int { 300 }
    @inline(never) func h1(_ x: Int) -> Int { x &* 7 &+ 3 }
}
@inline(never) func freeThreeHundred() -> Int { 300 }          // same body as HS.h0
@inline(never) func freeScale(_ x: Int) -> Int { x &* 7 &+ 3 }  // same body as HS.h1
@inline(never) func useHidden<T: Hidden>(_ t: T) -> Int { t.h0() &+ t.h1(5) }
// True behaviour: calls the two free functions, never a witness.
@inline(never) public func callsFree(_ x: Int) -> Int { freeThreeHundred() &+ freeScale(x) &+ 1 }
@inline(never) public func callsWitness() -> Int { useHidden(HS()) &+ 2 }
