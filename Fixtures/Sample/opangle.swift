// An operator whose name has an angle after its first character. The
// demangler prints an operator's name bare, so the `>` of `|>` and `~>`
// sits in the printed name before the parameter list:
//     static OpAngle.V.|> infix(OpAngle.V, OpAngle.V) -> Swift.Bool
//     OpAngle.~> infix(Swift.Double, Swift.Int) -> Swift.Double
// Each operator has a twin of the same shape under a plain name; the twins
// differ in one detail so that -O does not merge them.
precedencegroup Pipe { associativity: left }
infix operator |> : Pipe
infix operator ~> : Pipe

public struct V {
    public var a: Int
    public var b: Int
    // l is x0, x1 and r is x2, x3: `cmp x0, x3; cset lt`.
    // True behaviour: l.a < r.b.
    @inline(never) public static func |> (l: V, r: V) -> Bool { l.a < r.b }
    // `cmp x1, x2; cset lt`. True behaviour: l.b < r.a.
    @inline(never) public static func pipe(l: V, r: V) -> Bool { l.b < r.a }
}

// d is d0 and n is x0: `scvtf d1, x0; fadd d0, d0, d1`.
// True behaviour: d + Double(n), the second parameter converted.
@inline(never) public func ~> (d: Double, n: Int) -> Double { d + Double(n) }
// `scvtf d1, x0; fsub d0, d0, d1`. True behaviour: d - Double(n).
@inline(never) public func tilde(_ d: Double, _ n: Int) -> Double { d - Double(n) }

// a is x0 and b is x1. True behaviour: a*2 + b.
@inline(never) public func |> (a: Int, b: Int) -> Int { a &* 2 &+ b }
// `mov x0, x1; mov x1, x8; bl |>`. True behaviour: (y |> x) ^ x, the
// operator called with the two parameters swapped.
@inline(never) public func usePipe(_ x: Int, _ y: Int) -> Int { (y |> x) ^ x }
