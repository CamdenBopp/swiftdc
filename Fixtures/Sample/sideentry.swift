// A loop that the compiler enters at two blocks. `rsum` walks an array
// from its last index down to 0 and returns the sum of a[i] * i. At -O
// the entry computes count - 1 and, when that is positive, jumps into
// the middle of the loop with the counter at count - 1. The path for
// count - 1 <= 0 enters at another block with the counter at 0. The
// counter has no single starting value, so `var i = 0` would be true
// on one entry only.
@inline(never) public func rsum(_ a: [Int]) -> Int {
    var s = 0
    for i in stride(from: a.count - 1, through: 0, by: -1) { s &+= a[i] &* i }
    return s
}
