import Foundation
import Testing
@testable import SwiftDecompilerCore

private let vaStartImages = ["O0", "O2", "Os"].map { "Fixtures/Sample/libVaStartCallee.\($0).dylib" }

/// vastartcallee.c at three levels: a call to a C variadic defined in the
/// image ends in `…`. Its variadic arguments are on the stack, and the
/// callee's `va_start` only makes the address of that area, so the body has
/// no incoming-stack load and the call read `vsum(3)` for
/// `vsum(3, 10, 20, 30)`.
@Test(arguments: vaStartImages)
func aCallToAnInImageVariadicEndsInEllipsisIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func structured(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName == name }, "no \(name)").renderStructured()
    }
    let sum = try structured("_use_vsum")
    #expect(sum.contains("vsum(3, …)"), Comment(rawValue: sum))
    let doubles = try structured("_use_vdsum")
    #expect(doubles.contains("vdsum(2, …)"), Comment(rawValue: doubles))
    // The named argument is unread at -O2 and -Os, so only the tail is left.
    let sentinel = try structured("_use_vsent")
    #expect(sentinel.range(of: #"\bvsent\([^)]*…\)"#, options: .regularExpression) != nil, Comment(rawValue: sentinel))
    let log = try structured("_use_logv")
    #expect(log.range(of: #"\blogv\([^)]*…\)"#, options: .regularExpression) != nil, Comment(rawValue: log))
    let first = try structured("_use_vfirst")
    #expect(first.contains("vfirst(1, …)"), Comment(rawValue: first))
    // Fixed arity, register arguments only: complete.
    let fixed = try structured("_use_fixed1")
    #expect(fixed.contains("fixed1(3)") && !fixed.contains("…"), Comment(rawValue: fixed))
    let two = try structured("_use_two")
    #expect(two.contains("two(4, 9)") && !two.contains("…"), Comment(rawValue: two))
}

private func facts(_ words: [UInt32]) throws -> CalleeRegisterFacts {
    let engine = try #require(CapstoneEngine())
    let bytes = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(bytes, address: 0x1000)
    try #require(decoded.count == words.count)
    let function = DisassembledFunction(
        symbol: "_callee", demangledName: nil, startAddress: 0x1000,
        instructions: decoded.map { Instruction(address: $0.address, text: $0.text,
            controlFlow: $0.controlFlow, branchTarget: $0.branchTarget, detail: $0.detail) },
        source: .symbol)
    var summaries = [UInt64(0x1000): try #require(CalleeRegisterSummary.of(function))]
    return try #require(CalleeRegisterFacts.finish(&summaries).facts[0x1000])
}

/// The summary on its own. `va_start` loads nothing from the incoming area
/// and still may take stack arguments; the address of a local does not.
@Test func aBodyThatTakesTheAddressOfItsIncomingStackMayTakeStackArguments() throws {
    // vsum at -O2: sub sp, #16; add x8, sp, #16; str x8, [sp, #8]; … every
    // read goes through the saved pointer.
    let variadic = try facts([
        0xd10043ff, 0x910043e8, 0xf90007e8, 0x7100041f, 0x5400014b, 0x52800008, 0xf94007e9, 0x9100212a,
        0xf90007ea, 0xb9400129, 0x0b080128, 0x71000400, 0x54ffff41, 0x14000002, 0x52800008, 0xaa0803e0,
        0x910043ff, 0xd65f03c0,
    ])
    #expect(!variadic.readsIncomingStack)
    #expect(variadic.frameReachPoints == [0])
    #expect(variadic.mayTakeStackArguments)
    // sub sp, #32; add x8, sp, #8; str x8, [sp]; add sp, #32; ret
    let local = try facts([0xd10083ff, 0x910023e8, 0xf90003e8, 0x910083ff, 0xd65f03c0])
    #expect(local.frameReachPoints.isEmpty)
    #expect(!local.mayTakeStackArguments)
    // ldr x0, [sp]; ret: the direct load still counts.
    let direct = try facts([0xf94003e0, 0xd65f03c0])
    #expect(direct.readsIncomingStack && direct.mayTakeStackArguments)
}
