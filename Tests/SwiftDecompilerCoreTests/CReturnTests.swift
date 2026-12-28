import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A C function has no signature in the binary. Where the value in x0 at
/// its `ret` can be spelled it reads `return // x0 = …`. Where it cannot,
/// or the result is in d0, the function read as void: creturn.c's
/// `cr_between` (`return a > 5 && a < 100` at -O0) read a bare `return`,
/// and `cr_scale` (`return cr_fuse(a) * a + b`) read `cr_fuse(…)` and
/// nothing after it, the same as `cr_void`, which returns nothing.

private func words(_ words: [UInt32]) throws -> [BasicBlock] {
    let engine = try #require(CapstoneEngine())
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    let instructions = decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    return DisassembledFunction(symbol: "_f", demangledName: nil, startAddress: 0x1000,
                                instructions: instructions, source: .address).basicBlocks()
}

private let movX0One: UInt32 = 0xd2800020      // mov x0, #1
private let movX0Two: UInt32 = 0xd2800040      // mov x0, #2
private let call: UInt32 = 0x940003ff          // bl
private let ret: UInt32 = 0xd65f03c0

private func written(_ blocks: [BasicBlock], at address: UInt64) -> [Bool]? {
    Disassembler.resultRegistersWritten(in: blocks)[address].map { [$0.general, $0.floating] }
}

/// A result register counts as written only where an instruction of the
/// function wrote it after the last call, on every path to the `ret`.
@Test func aResultRegisterIsWrittenOnlyAfterTheLastCallOnEveryPath() throws {
    // mov x0, #1; ret
    #expect(written(try words([movX0One, ret]), at: 0x1004) == [true, false])
    // bl; ret: what the call left.
    #expect(written(try words([call, ret]), at: 0x1004) == [false, false])
    // mov x0, #1; bl; ret: the call is a barrier.
    #expect(written(try words([movX0One, call, ret]), at: 0x1008) == [false, false])
    // bl; mov x0, #1; ret
    #expect(written(try words([call, movX0One, ret]), at: 0x1008) == [true, false])
    // cbz x1, +8; mov x0, #1; ret: written on one path only.
    #expect(written(try words([0xb4000041, movX0One, ret]), at: 0x1008) == [false, false])
    // cbz x1, +12; mov x0, #1; b +8; mov x0, #2; ret: written on both.
    #expect(written(try words([0xb4000061, movX0One, 0x14000002, movX0Two, ret]), at: 0x1010) == [true, false])
    // fmov d0, x1; ret: the floating result, and not x0.
    #expect(written(try words([0x9e670020, ret]), at: 0x1004) == [false, true])
    // mov x1, #1; ret: another register.
    #expect(written(try words([0xd2800021, ret]), at: 0x1004) == [false, false])
}

private func structured(_ symbol: String, in image: String) async throws -> [String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    return try #require(functions.first { $0.symbol == symbol }, "\(symbol)").renderStructured()
        .components(separatedBy: "\n").dropFirst().dropLast().map { $0.trimmingCharacters(in: .whitespaces) }
}

@Test(arguments: ["libCReturn.O0.dylib", "libCReturn.O2.dylib"])
func aCFunctionsWrittenResultIsShownIfPresent(image: String) async throws {
    guard let scale = try await structured("_cr_scale", in: image) else { return }
    // The result is d0, written by `fmadd` after the call.
    #expect(scale == ["cr_fuse(…)", "return // d0 = ?"], "\(scale)")
    // It ends right after a call and returns nothing. At -O2 the call is
    // a tail call, `b cr_sink`, at -O0 `bl cr_sink; ret`, and nothing in
    // the image says whether what cr_sink leaves in x0 is a result: both
    // levels say the same.
    let void = try #require(try await structured("_cr_void", in: image))
    #expect(void == ["cr_sink(…)", "return // x0 = ?"], "\(void)")
    // A value that can be spelled is still spelled.
    let pick = try #require(try await structured("_cr_pick", in: image))
    #expect(pick.last == "return // x0 = ((arg0 >= 0) ? 2 : 1)", "\(pick)")
    if image == "libCReturn.O0.dylib" {
        // `and w0, w8, #1` of a value reloaded from a slot two paths wrote.
        let between = try #require(try await structured("_cr_between", in: image))
        #expect(between.last == "return // x0 = ?", "\(between)")
    }
}

/// `main` of the compare-branch-width oracle leaves ten nested checks by
/// one `ret` block, which holds nothing but the return. Such a block is
/// repeated at each path that reaches it, with or without the note on its
/// registers: under a label it took a `goto` from every check.
@Test func aReturnThatNamesItsRegistersIsRepeatedAtEachPathIfPresent() async throws {
    guard let lines = try await structured("_main", in: "compare-branch-width-O2-oracle") else { return }
    let returns = lines.indices.filter { lines[$0] == "return // x0 = ?" }
    #expect(returns.count > 1, "\(lines)")
    for index in returns where index > 0 && lines[index - 1].hasSuffix(":") {
        let label = String(lines[index - 1].dropLast())
        #expect(!lines.contains("goto \(label)"), "\(label)")
    }
}

/// A Swift function has a signature, which says whether it returns a
/// value. The note is for functions that have none. A value witness
/// prints none, and the helpers whose runtime contract returns a value keep
/// the note (ValueWitnessReturnTests, LazyWitnessReturnTests).
@Test func aFunctionWithASignatureGetsNoRegisterNoteIfPresent() async throws {
    let path = "Fixtures/Sample/libF4.Onone.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let swift = functions.filter {
        Disassembler.isSwiftMangled($0.symbol) && !Disassembler.signaturelessSwiftHelperReturnsAValue($0.displayName)
    }
    try #require(swift.count > 20)
    for function in swift {
        #expect(function.instructions.allSatisfy { !ControlFlowStructure.namesWrittenRegisters($0) }, "\(function.displayName)")
    }
}

/// A leaf with no call, branch or store, whose value the tracer cannot
/// hold, has no fact of any kind, and the pass that notes the registers
/// was skipped for it: `lr_mix` in leafreturn.s (`a = (a + b) ^ c`, forty
/// times) read `// no statement recovered from 81 instructions`.
@Test func aLeafThatWroteItsResultSaysSoIfPresent() async throws {
    guard let mix = try await structured("_lr_mix", in: "libLeafReturn.dylib") else { return }
    #expect(mix == ["return // x0 = ?"], "\(mix)")
    // It stores through its argument and writes no result register.
    let none = try #require(try await structured("_lr_none", in: "libLeafReturn.dylib"))
    #expect(none == ["mem64[arg0] = 0"], "\(none)")
}

@Test func onlyAFunctionWithNoSignatureIsAskedForItsRegisters() throws {
    let engine = try #require(CapstoneEngine())
    // mov x0, #1; ret
    let data = Data([0x20, 0x00, 0x80, 0xd2, 0xc0, 0x03, 0x5f, 0xd6])
    let instructions = engine.disassemble(data, address: 0x1000).map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    func function(_ symbol: String, _ name: String?) -> DisassembledFunction {
        DisassembledFunction(symbol: symbol, demangledName: name, startAddress: 0x1000,
                             instructions: instructions, source: .symbol)
    }
    func asked(_ function: DisassembledFunction) -> Bool {
        Disassembler.writesUnprovenResult(function, cfg: FunctionCFG(function))
    }
    #expect(asked(function("_c_one", nil)))
    #expect(!asked(function("_$s1M3oneSiyF", "M.one() -> Swift.Int")))
    // A Swift symbol whose name is no signature: the compiler's own
    // helper, which the note is not for.
    #expect(!asked(function("_$s1M1TVMa", "type metadata accessor for M.T")))
    // A function that writes neither register.
    let none = DisassembledFunction(symbol: "_c_none", demangledName: nil, startAddress: 0x1000,
                                    instructions: Array(instructions.suffix(1)), source: .symbol)
    #expect(!asked(none))
}
