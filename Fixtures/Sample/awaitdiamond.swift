// Two awaits whose results are joined, with something else kept across the
// first: `diamondInt(c)` keeps c. At -O the first await's resume funclet
// then spills the register it was entered with, the awaited callee's
// context, beside the result: `ldr x20, [x22]; stp x22, x0, [x20, #0x10]`.
// That store is of the CHILD's context into this function's own, not of
// this context anywhere.
//
// TRUE: adFirst() = 10, adSecond() = 3, adThird() = 5.

@inline(never) public func adFirst() async -> Int { 10 }
@inline(never) public func adSecond() async -> Int { 3 }
@inline(never) public func adThird() async -> Int { 5 }

// True: c > 0 ? (first - second) + 202 = 209 : (first - third) + 202 = 207.
public func diamondInt(_ c: Int) async -> Int {
    let a = await adFirst()
    let b: Int
    if c > 0 { b = await adSecond() } else { b = await adThird() }
    return a &- b &+ 202
}

// The control that already rendered: nothing but the first result is kept.
// True: (first - second) + 203 = 210.
public func diamondOnResult() async -> Int {
    let a = await adFirst()
    let b: Int
    if a > 5 { b = await adSecond() } else { b = await adThird() }
    return a &- b &+ 203
}

// One arm only. True: c > 0 ? (first - second) + 204 = 211 : (first - 1) + 204 = 213.
public func oneArmInt(_ c: Int) async -> Int {
    let a = await adFirst()
    var b = 1
    if c > 0 { b = await adSecond() }
    return a &- b &+ 204
}

// A Bool kept across the await is spilled with a narrow store, which the
// tracer does not model: the chain stays declined.
public func diamondBool(_ c: Bool) async -> Int {
    let a = await adFirst()
    let b: Int
    if c { b = await adSecond() } else { b = await adThird() }
    return a &- b &+ 201
}
