// An async function with no suspension point returns by loading its own
// context's ResumeParent and branching through it, its result in x0 (or
// v0) as the continuation's argument.

public enum Mark { case none; case at(UInt8); case span(UInt8, UInt8) }

/// `ldr x1, [x22, #8]; mov w0, #17; br x1`. True result: 17.
@inline(never) public func constant() async -> Int { 17 }
/// True result: true, as w0 = 1.
@inline(never) public func yes() async -> Bool { true }
/// The float bank already worked. True result: x * 0.5.
@inline(never) public func half(_ x: Double) async -> Double { x * 0.5 }
/// An async function's integer formals are not seeded (x0 may be a leading
/// isolation parameter), so this stays unknown. True result: x + 1.
@inline(never) public func plusOne(_ x: Int) async -> Int { x &+ 1 }
/// Two words: not one register's value. True result: "seventeen!!!!!!!".
@inline(never) public func name() async -> String { "seventeen!!!!!!!" }
/// A payload enum's constant case is not one register's integer: its
/// bytes name no case here, and it must not read as a number.
@inline(never) public func marked() -> Mark { .at(7) }
@inline(never) public func markedLater() async -> Mark { .at(7) }

@inline(never) public func drive(_ x: Int) async -> Int {
    let m: Int = if case .at(let v) = marked() { Int(v) } else { 0 }
    let n: Int = if case .at(let v) = await markedLater() { Int(v) } else { 0 }
    return await constant() &+ (await yes() ? 1 : 0) &+ Int(await half(Double(x))) &+ (await plusOne(x)) &+ (await name()).count &+ m &+ n
}
