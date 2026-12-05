// An await inside a rotated loop (-O). The first lap's await is issued by
// the entry; every later lap's is issued by the resume funclet itself,
// which stores its own start as the callee context's resume pointer
// (`adrp x8; add x8, x8, #<own start>; stp x22, x8, [x0]`) and tail-calls
// g (`b g`). The funclet is its own continuation.
//
// sumLoop: the sum of g(i) for i in 0..<n, awaiting g on every lap.
// sumOnce: one await, the control: its resume funclet awaits nothing.
@inline(never) public func g(_ x: Int) async -> Int { x &+ 1 }

@inline(never)
public func sumLoop(_ n: Int) async -> Int {
    var s = 0
    var i = 0
    while i < n { s &+= await g(i); i &+= 1 }
    return s
}

@inline(never)
public func sumOnce(_ n: Int) async -> Int {
    let v = await g(n)
    return v &* 3
}
