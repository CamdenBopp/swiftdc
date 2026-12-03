import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An async function's mangled name is the same whether or not it takes
/// the two isolation words of `nonisolated(nonsending)` ahead of its
/// formals, so an async entry seeded no general formal at all. A function
/// that hops to the generic executor on entry has no isolation
/// (SILGenConcurrency.cpp, `emitExpectedExecutorProlog`), so its formals
/// start at x0. asyncplain.swift's `Bank.plain` stores x to the frame,
/// hops, and returns x + 1 from its resume funclet, which read `return ?`.

private let saveArgument: UInt32 = 0xf9000ac0   // str x0, [x22, #0x10]
private let zeroX1: UInt32 = 0xd2800001         // mov x1, #0
private let zeroX2: UInt32 = 0xd2800002         // mov x2, #0
private let branch: UInt32 = 0x14000100         // b
private let call: UInt32 = 0x940003ff           // bl

private func decoded(_ words: [UInt32]) throws -> [Instruction] {
    let engine = try #require(CapstoneEngine())
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    return decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
}

private func hops(_ words: [UInt32], hopAt: UInt64? = nil) throws -> Bool {
    let instructions = try decoded(words)
    let last = instructions[instructions.count - 1].address
    return Disassembler.hopsToGenericExecutor(instructions) { $0 == (hopAt ?? last) }
}

@Test func anEntryThatHopsToTheGenericExecutorFirstIsRecognised() throws {
    #expect(try hops([saveArgument, zeroX1, zeroX2, branch]))
    // The zeros in the other order.
    #expect(try hops([zeroX2, saveArgument, zeroX1, branch]))
}

@Test func anyOtherEntryProvesNothing() throws {
    // The executor is a value: mov x1, x3.
    #expect(try !hops([saveArgument, 0xaa0303e1, zeroX2, branch]))
    // Only one word of it is zero.
    #expect(try !hops([saveArgument, zeroX1, branch]))
    // Zeroed and then given a value: mov x2, x4.
    #expect(try !hops([zeroX1, zeroX2, 0xaa0403e2, branch]))
    // A non-zero constant: mov x1, #1.
    #expect(try !hops([0xd2800021, zeroX2, branch]))
    // A call comes first.
    #expect(try !hops([call, zeroX1, zeroX2, branch]))
    // A conditional branch out of the function comes first: cbz x0, +0x100.
    #expect(try !hops([0xb4000800, zeroX1, zeroX2, branch]))
    // The branch is no executor hop.
    #expect(try !hops([zeroX1, zeroX2, branch], hopAt: 0))
    // Another branch enters before the hop: b.eq back to the second instruction.
    #expect(try !hops([zeroX1, zeroX2, branch, 0x54ffffc0], hopAt: 0x1008))
}

@Test func aParameterIsCarriedAcrossTheEntryHopIfPresent() async throws {
    let path = "Fixtures/Sample/libAsyncPlain.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let resume = try #require(functions.first {
        $0.displayName.contains("resume partial function for AsyncPlain.Bank.plain(")
    })
    #expect(resume.renderStructured().contains("return (arg0 + 1)"), "\(resume.renderStructured())")
}

/// A specialization can have a nil isolation folded into it, so the hop
/// in one proves nothing about the unspecialized ABI.
@Test func aSpecializationsHopProvesNothing() throws {
    let instructions = try decoded([saveArgument, zeroX1, zeroX2, branch])
    func named(_ name: String) -> DisassembledFunction {
        DisassembledFunction(symbol: "_$s1M1fyS2iYaF", demangledName: name, startAddress: 0x1000,
                             instructions: instructions, source: .symbol)
    }
    func proves(_ name: String) -> Bool {
        Disassembler.hopsToGenericExecutorOnEntry(named(name)) { $0 == 0x100c }
    }
    #expect(proves("M.f(Swift.Int) async -> Swift.Int"))
    #expect(!proves("function signature specialization <Arg[0] = Dead> of M.f(Swift.Int) async -> Swift.Int"))
    #expect(!proves("generic specialization <Swift.Int> of M.g<A>(A) async -> A"))
}

/// The hop takes the resume function and the executor's two words. With
/// the entry's formals seeded, a hop laid out by position listed them
/// after those three: `long`, with nine Int formals, read
/// `swift_task_switch(resume, 0, 0, arg3, arg4, arg5, arg6, arg7)`.
@Test func theExecutorHopTakesThreeWordsIfPresent() async throws {
    let path = "Fixtures/Sample/libAsyncIsolation.O.concurrent.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let long = try #require(functions.first { $0.displayName.hasPrefix("AsyncIsolation.long(") })
    let hop = try #require(long.instructions.last { DisassembledFunction.calleeName(of: $0) == "swift_task_switch" })
    #expect(hop.callArguments?.count == 3 && hop.callArguments?.suffix(2) == ["0", "0"], "\(String(describing: hop.callArguments))")
}

/// A stripped clone has no name to say it is a specialization, so the hop
/// in it passes the instruction test. That is harmless: the proof only
/// keeps the formals the function's own signature places, and a function
/// with no signature has none to keep. Nothing is seeded for it.
@Test func aStrippedCloneThatHopsSeedsNothing() throws {
    let stripped = DisassembledFunction(
        symbol: "sub_1000", demangledName: nil, startAddress: 0x1000,
        instructions: try decoded([saveArgument, zeroX1, zeroX2, branch]), source: .address)
    #expect(Disassembler.hopsToGenericExecutorOnEntry(stripped) { $0 == 0x100c })
    #expect(Disassembler.swiftScalarArgumentRegisters(
        of: stripped, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex()) == nil)
}
