import Foundation
import Testing
@testable import SwiftDecompilerCore

private func functions(_ path: String) async throws -> [DisassembledFunction]? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler().disassemble(path: path) }
}

private func invoke(in function: DisassembledFunction) throws -> Instruction {
    try #require(function.instructions.first { $0.controlFlow == .call && $0.branchTarget == nil && $0.callee == nil },
                 "no indirect call in \(function.displayName)")
}

/// blockformal.swift at three levels: `bl _Block_copy; ldr x8, [x0, #0x10];
/// blr x8` with the copy still in x0 is that block's invoke. It read
/// `indirect_call(?, recovered_args: [r0, arg1, …])`: the block is the
/// thing called, not a value passed to something unknown.
@Test(arguments: ["Onone", "O", "Osize"])
func aCopiedBlocksInvokeNamesTheBlockIfPresent(level: String) async throws {
    guard let functions = try await functions("Fixtures/Sample/libBlockFormal.\(level).dylib") else { return }
    let function = try #require(functions.first { $0.displayName.hasPrefix("BlockFormal.callBlock(") })
    let call = try invoke(in: function)
    #expect(call.blockInvokeTarget == "r0")
    #expect(call.annotation?.contains("invoke=r0") == true)
    // The block stays the first value of the call; only the render leaves it out.
    #expect(call.callArguments?.first == "r0")
    for text in [function.renderStructured(), function.renderPseudo()] {
        #expect(text.contains("r0(recovered_args: [\(level == "Onone" ? "(arg1 & 0xffffffff)" : "arg1"), …])"), Comment(rawValue: text))
        #expect(!text.contains("indirect_call"), Comment(rawValue: text))
    }
}

/// blockinvoke.c: the same shape from C, beside three calls through the
/// same kind of load that are no block invoke: the word at +0x18, another
/// object in x0, and an object `malloc` returned.
@Test(arguments: ["O0", "O1", "Os"])
func onlyACopiedBlocksInvokeWordWithTheBlockInX0IsAnInvokeIfPresent(level: String) async throws {
    guard let functions = try await functions("Fixtures/Sample/libBlockInvoke.\(level).dylib") else { return }
    func function(_ name: String) throws -> DisassembledFunction {
        try #require(functions.first { $0.displayName == name }, "no \(name)")
    }
    let real = try function("_realInvoke")
    #expect(try invoke(in: real).blockInvokeTarget == "_Block_copy(arg0)")
    #expect(real.renderStructured().contains("_Block_copy(arg0)(recovered_args: [arg1, …])"), Comment(rawValue: real.renderStructured()))
    for name in ["_wrongField", "_wrongObject"] + (level == "Os" ? [] : ["_notACopy"]) {
        let control = try function(name)
        #expect(try invoke(in: control).blockInvokeTarget == nil, "\(name)")
        #expect(control.renderStructured().contains("indirect_call(?, recovered_args: ["), Comment(rawValue: control.renderStructured()))
    }
}

/// An authenticated call (`blraaz x8` on arm64e) is not claimed, and a
/// `_Block_copy` the image defines itself is not the library's.
@Test func anAuthenticatedCallAndAnInImageCopyAreNoBlockInvokeIfPresent() async throws {
    if let functions = try await functions("Fixtures/Sample/libBlockInvoke.arm64e.dylib") {
        let real = try #require(functions.first { $0.displayName == "_realInvoke" })
        let call = try invoke(in: real)
        #expect(call.text.contains("blraaz"))
        #expect(call.blockInvokeTarget == nil)
    }
    if let functions = try await functions("Fixtures/Sample/libBlockInvokeOwn.dylib") {
        let own = try #require(functions.first { $0.displayName == "_ownCopyInvoke" })
        #expect(try invoke(in: own).blockInvokeTarget == nil)
        #expect(own.renderStructured().contains("indirect_call(?, recovered_args: ["), Comment(rawValue: own.renderStructured()))
    }
}
