import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A caller arms x21 with zero before a call. Whatever the callee is, x21
/// afterwards is zero where the call returned and non-zero where it threw:
/// a callee that throws nothing hands the zero back. The tracer holds that
/// as a value of the call, so a test of it is an error check by proof and
/// the structurer need not judge the test by its text.

private func body(_ words: [UInt32], callees: [String]) throws -> DisassembledFunction {
    let engine = try #require(CapstoneEngine())
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    var names = callees[...]
    let instructions = decoded.map { item in
        Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
            branchTarget: item.branchTarget, detail: item.detail,
            callee: .kept(item.controlFlow == .call ? names.popFirst() : nil))
    }
    return DisassembledFunction(symbol: "_armed", demangledName: nil, startAddress: 0x1000,
                                instructions: instructions, source: .address)
}

/// `mov x21, #0; bl sub; bl thrower; mov x0, x21; ret`. The first callee
/// has no name, so x21 after it is what that call left. That is still an
/// armed register for the second call, whose signature throws: x21 at the
/// exit is the second call's error.
@Test func aRegisterACallLeftIsStillArmedForTheNextCall() throws {
    let words: [UInt32] = [0xd2800015, 0x940003ff, 0x940003fe, 0xaa1503e0, 0xd65f03c0]
    let function = try body(words, callees: ["sub_2000", "Kit.thrower() throws -> ()"])
    let analysis = ValueTracer().analyze(function)
    #expect(analysis.exitValues[0x1010] == .callError(0x1008), "\(String(describing: analysis.exitValues[0x1010]))")
}

private func structured(_ prefix: String, in image: String) async throws -> [String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix(prefix) }, "\(prefix) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
}

/// `F4.runStash` calls `Optional.map` through a pointer with x21 zeroed
/// and traps where x21 is set afterwards. The callee has no signature
/// here; the test read `if (x21 != 0)`.
@Test func aTestAfterAnArmedCallIsAnErrorCheckIfPresent() async throws {
    guard let stash = try await structured("F4.runStash(", in: "libF4.Onone.dylib") else { return }
    #expect(stash.contains("if (error != nil) {") && !stash.contains { $0.contains("x21") }, "\(stash)")
}

/// `F3Errors.loopT` calls a typed-throwing function in a loop and goes
/// round where x21 is zero (`cbz x21`): `error == nil`, not its inverse.
@Test func aTestOfATypedCallsFlagIsAnErrorCheckIfPresent() async throws {
    guard let loop = try await structured("F3Errors.loopT(", in: "libF3Errors.Onone.dylib") else { return }
    #expect(loop.contains("if (error == nil) {") && !loop.contains { $0.contains("x21") }, "\(loop)")
}

/// `foreignPIDDirect` returns `d0 + d0` where `getpid` left no error and
/// a constant where it did. That choice renders as none, so `getpid`'s
/// result is read nowhere and is not bound to a name.
@Test func aResultChosenOnACallsFlagBindsNothingIfPresent() async throws {
    guard let direct = try await structured("NamedABIClient.foreignPIDDirect(", in: "libNamedABIClient.O.dylib") else { return }
    #expect(direct.contains("getpid(…)") && !direct.contains { $0.hasPrefix("let ") }, "\(direct)")
    #expect(direct.contains("if (error != nil) {"), "\(direct)")
}

/// A test of the left value against zero is an error check in either
/// operand order, and against nothing but zero.
@Test func aTestOfTheLeftValueAgainstZeroIsAnErrorCheck() {
    #expect(Disassembler.callOutcomeTest(.binary(.notEqual, .callLeftError(4), .immediate(0))) == true)
    #expect(Disassembler.callOutcomeTest(.binary(.equal, .immediate(0), .callLeftError(4))) == false)
    #expect(Disassembler.callOutcomeTest(.binary(.equal, .callLeftError(4), .immediate(1))) == nil)
    #expect(Disassembler.callOutcomeTest(.binary(.notEqual, .callResult(4), .immediate(0))) == nil)
}
