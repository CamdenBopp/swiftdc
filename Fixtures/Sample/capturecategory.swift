// A closure specialization names each capture by its type, by value or by
// address alike: both specializations of `run` below print
// `Argument Types : [Swift.Int]`. In `byValue` the second register is the
// Int `k`. In `byAddress` it is the address of `acc` (`add x1, sp, #8`), and
// the specialized body loads through it and stores back (`ldr x9, [x1]` …
// `str x9, [x1]`).
//
// True behaviour: byValue(k, n) folds `i * k + 5` over 0..<n. byAddress
// passes the address of its local, the callee leaves the last `acc` there,
// and the result is that fold xor the updated `acc`, not xor `k`.

@inline(never)
public func run(_ n: Int, _ f: (Int) -> Int) -> Int {
    var total = 3
    for i in 0..<n { total = total &* 31 &+ f(i) }
    return total
}

@inline(never)
public func byValue(_ k: Int, _ n: Int) -> Int {
    run(n) { $0 &* k &+ 5 }
}

@inline(never)
public func byAddress(_ k: Int, _ n: Int) -> Int {
    var acc = k
    let r = run(n) { acc = acc &+ $0 &* 7; return acc }
    return r ^ acc
}
