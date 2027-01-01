import Ccapstone
import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A vtable slot is a pointer, and only a 64-bit general register takes
/// one. `ldr` is also the mnemonic of a 32-bit load and of a
/// floating-point one: `ldr x8, [x0]; ldr w1, [x8, #0x30]` reads the
/// InstanceSize word of class metadata, and `GEnc.__deallocating_deinit`
/// (foreignsuper.swift) read `swift_deallocClassInstance(self,
/// (ForeignSuper.GEnc.mine() -> A & 0xffffffff), ?)`.

private let loadIsa: UInt32 = 0xF940_0288       // ldr x8, [x20]
private let loadSlotX9: UInt32 = 0xF940_2D09    // ldr x9, [x8, #0x58]
private let loadWordW9: UInt32 = 0xB940_5909    // ldr w9, [x8, #0x58]
private let loadDoubleD0: UInt32 = 0xFD40_2D00  // ldr d0, [x8, #0x58]
private let moveX9D0: UInt32 = 0x9E66_0009      // fmov x9, d0
private let jumpX9: UInt32 = 0xD61F_0120        // br x9
private let ret: UInt32 = 0xD65F_03C0

private func method(_ words: [UInt32]) throws -> (function: DisassembledFunction, load: StructuredInsn) {
    let engine = try #require(CapstoneEngine())
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    let load = try #require(decoded[1].detail)
    try #require(load.id == AARCH64_INS_LDR && load.operands.count == 2)
    let function = DisassembledFunction(
        symbol: "slotLoad", demangledName: nil, startAddress: 0x1000,
        instructions: decoded.map { item in
            Instruction(address: item.address, text: item.text, annotation: nil,
                        controlFlow: item.controlFlow, branchTarget: item.branchTarget, detail: item.detail)
        }, source: .address)
    return (function, load)
}

private func mentionsSlot(_ value: AbstractValue?) -> Bool {
    value.map { String(describing: $0).contains("selfVTableMethod") } ?? false
}

@Test func aPointerWidthLoadThroughSelfsIsaIsAVTableSlot() throws {
    let (function, load) = try method([loadIsa, loadSlotX9, jumpX9])
    try #require(load.operands[0].operand.register == PhysReg(kind: .gpr, number: 9, widthBits: 64))
    let trace = ValueTracer().analyze(function, entry: .swiftInstance(scalarArguments: [:]))
    #expect(trace.indirectControlFlowTargets[0x1008] == .selfVTableMethod(offset: 0x58))
}

@Test func aWordLoadThroughSelfsIsaIsNoVTableSlot() throws {
    let (function, load) = try method([loadIsa, loadWordW9, jumpX9])
    try #require(load.operands[0].operand.register == PhysReg(kind: .gpr, number: 9, widthBits: 32))
    let trace = ValueTracer().analyze(function, entry: .swiftInstance(scalarArguments: [:]))
    let target = trace.indirectControlFlowTargets[0x1008]
    #expect(!mentionsSlot(target), Comment(rawValue: String(describing: target)))
}

@Test func aFloatingPointLoadThroughSelfsIsaIsNoVTableSlot() throws {
    // Returned in d0, and moved back to a general register and jumped to.
    let (returned, load) = try method([loadIsa, loadDoubleD0, ret])
    try #require(load.operands[0].operand.register == PhysReg(kind: .vector, number: 0, widthBits: 64))
    let result = ValueTracer().analyze(returned, entry: .swiftInstance(scalarArguments: [:])).exitFloatValues[0x1008]
    #expect(!mentionsSlot(result), Comment(rawValue: String(describing: result)))
    let (jumped, _) = try method([loadIsa, loadDoubleD0, moveX9D0, jumpX9])
    let target = ValueTracer().analyze(jumped, entry: .swiftInstance(scalarArguments: [:]))
        .indirectControlFlowTargets[0x100c]
    #expect(!mentionsSlot(target), Comment(rawValue: String(describing: target)))
}

@Test func theInstanceSizeWordOfClassMetadataIsUnknownIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libForeignSuper.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("ForeignSuper.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            let dealloc = try body("GEnc.__deallocating_deinit", flat: flat)
            #expect(dealloc.contains("swift_deallocClassInstance(self, ?, ?)"), Comment(rawValue: dealloc))
            // At -Osize the allocation is outlined and the word is not shown.
            if level != "Osize" {
                let allocating = try body("Enc.__allocating_init()", flat: flat)
                #expect(allocating.contains("swift_allocObject(Self, ?, ?)"), Comment(rawValue: allocating))
            }
        }
    }
}
