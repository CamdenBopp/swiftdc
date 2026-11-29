import Ccapstone
import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint M07-a. An arm64e import stub authenticates the pointer it loads:
/// `braa x16, x17` with the slot's address in x17, for a slot bound signed
/// with key IA and its own address. The slot named the import and that
/// was the whole proof; the branch's key and modifier were not compared
/// with how the slot is signed. authstub.m states the true behaviour, and
/// what a stub with the wrong key does: fault.
/// The current pointer format (24-bit bind ordinals) and the first one.
private let fixtures = ["Fixtures/Sample/libAuthStub.arm64e.dylib",
                        "Fixtures/Sample/libAuthStub.arm64e.macos11.dylib"]
private let braaX16X17: UInt32 = 0xd71f_0a11
private let brabX16X17: UInt32 = 0xd71f_0e11

private func kept(in path: String) async throws -> String {
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "auth_stub_kept")
    }
    return try #require(functions.first { $0.symbol == "_auth_stub_kept" }).renderStructured()
}

/// The control: the linker's own stubs match their slots, so the retain is
/// the runtime's and is hidden as bookkeeping.
@Test(arguments: fixtures)
func aStubThatAuthenticatesAsItsSlotIsSignedKeepsItsContractIfPresent(fixture: String) async throws {
    guard FileManager.default.fileExists(atPath: fixture) else { return }
    let text = try await kept(in: fixture)
    #expect(text.contains("1 runtime call hidden"), Comment(rawValue: text))
    #expect(!text.contains("objc_retain("), Comment(rawValue: text))
}

/// Every stub's `braa x16, x17` rewritten to `brab x16, x17`: key IB
/// against a slot signed with IA. The call is still to the stub that names
/// `objc_retain`, and is no longer proven to arrive there, so it is not
/// hidden as the runtime's.
@Test(arguments: fixtures)
func aStubThatAuthenticatesWithAnotherKeyLosesItsContractIfPresent(fixture: String) async throws {
    guard FileManager.default.fileExists(atPath: fixture) else { return }
    let image = try BinaryLoader.load(path: fixture)
    let stubs = try #require(image.sections.first { $0.sectionName == "__auth_stubs" })
    var data = try Data(contentsOf: URL(fileURLWithPath: fixture))
    var rewritten = 0
    for offset in stride(from: Int(stubs.offset), to: Int(stubs.offset) + Int(stubs.size), by: 4) {
        let range = offset..<offset + 4
        let word = data.subdata(in: range).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        guard word == braaX16X17 else { continue }
        withUnsafeBytes(of: brabX16X17.littleEndian) { data.replaceSubrange(range, with: $0) }
        rewritten += 1
    }
    try #require(rewritten >= 2, "no authenticated stub found to rewrite")
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("swiftdc-auth-stub-\(UUID().uuidString).dylib")
    try data.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    let text = try await kept(in: url.path)
    #expect(text.contains("objc_retain("), Comment(rawValue: text))
    #expect(!text.contains("runtime call hidden"), Comment(rawValue: text))
}

/// The rule itself, on hand-built islands.
@Test func anIslandAuthenticatesOnlyAsItsSlotIsSigned() {
    typealias Signature = RuntimeFunctionReference.PointerSignature
    let x16 = PhysReg(kind: .gpr, number: 16, widthBits: 64)
    let x17 = PhysReg(kind: .gpr, number: 17, widthBits: 64)
    func operand(_ value: StructuredOperand) -> StructuredOperandInfo {
        StructuredOperandInfo(operand: value, shift: (AARCH64_SFT_INVALID, 0), extender: AARCH64_EXT_INVALID)
    }
    func instruction(_ id: aarch64_insn, _ operands: [StructuredOperand], _ address: UInt64,
                     flow: ControlFlow = .sequential) -> Instruction {
        Instruction(address: address, text: "", controlFlow: flow,
                    detail: StructuredInsn(id: id, conditionCode: AArch64CC_Invalid, updatesFlags: false,
                                           writeback: false, postIndex: false, operands: operands.map(operand)))
    }
    /// `adrp x17; add x17, #add; ldr x16, [x17]; <branch>`: x17 holds 0x5000 + add.
    func island(_ branch: aarch64_insn, modifier: PhysReg?, add: Int64 = 32) -> [Instruction] {
        [
            instruction(AARCH64_INS_ADRP, [.register(x17), .immediate(0x5000)], 0x1000),
            instruction(AARCH64_INS_ADD, [.register(x17), .register(x17), .immediate(add)], 0x1004),
            instruction(AARCH64_INS_LDR, [.register(x16), .memory(base: x17, index: nil, displacement: 0)], 0x1008),
            instruction(branch, [.register(x16)] + (modifier.map { [.register($0)] } ?? []), 0x100c, flow: .branch),
        ]
    }
    func holds(_ island: [Instruction], _ signature: Signature?, slot: UInt64 = 0x5020) -> Bool {
        RuntimeFunctionReference.islandAuthenticates(island, slot: slot, signedAs: signature)
    }
    let ia = Signature(key: 0, addressDiversified: true, diversity: 0)
    let ib = Signature(key: 1, addressDiversified: true, diversity: 0)
    // The linker's stub and its slot.
    #expect(holds(island(AARCH64_INS_BRAA, modifier: x17), ia))
    #expect(holds(island(AARCH64_INS_BRAB, modifier: x17), ib))
    // The other key, either way round.
    #expect(!holds(island(AARCH64_INS_BRAA, modifier: x17), ib))
    #expect(!holds(island(AARCH64_INS_BRAB, modifier: x17), ia))
    // A slot signed without its address, or with a discriminator.
    #expect(!holds(island(AARCH64_INS_BRAA, modifier: x17), Signature(key: 0, addressDiversified: false, diversity: 0)))
    #expect(!holds(island(AARCH64_INS_BRAA, modifier: x17), Signature(key: 0, addressDiversified: true, diversity: 7)))
    // A modifier that is not the slot's address: another register, or
    // x17 holding another address.
    #expect(!holds(island(AARCH64_INS_BRAA, modifier: x16), ia))
    #expect(!holds(island(AARCH64_INS_BRAA, modifier: x17), ia, slot: 0x5028))
    // An authenticating branch on an unsigned slot, and a plain one on a
    // signed slot.
    #expect(!holds(island(AARCH64_INS_BRAA, modifier: x17), nil))
    #expect(!holds(island(AARCH64_INS_BR, modifier: nil), ia))
    #expect(holds(island(AARCH64_INS_BR, modifier: nil), nil))
    // The zero-modifier forms go with a slot signed by the key alone.
    #expect(holds(island(AARCH64_INS_BRAAZ, modifier: nil), Signature(key: 0, addressDiversified: false, diversity: 0)))
    #expect(holds(island(AARCH64_INS_BRABZ, modifier: nil), Signature(key: 1, addressDiversified: false, diversity: 0)))
    #expect(!holds(island(AARCH64_INS_BRAAZ, modifier: nil), ia))
    #expect(!holds(island(AARCH64_INS_BRABZ, modifier: nil), Signature(key: 0, addressDiversified: false, diversity: 0)))
}

/// Every slot of `__auth_got` re-signed, in a copy, with a discriminator of
/// 7 (bits 32 to 47 of an authenticated bind). The stubs blend in only the
/// slot's address, so they no longer authenticate what the slots hold.
@Test(arguments: fixtures)
func aSlotSignedWithADiscriminatorTheStubDoesNotUseLosesItsContractIfPresent(fixture: String) async throws {
    guard FileManager.default.fileExists(atPath: fixture) else { return }
    let image = try BinaryLoader.load(path: fixture)
    let slots = try #require(image.sections.first { $0.sectionName == "__auth_got" })
    var data = try Data(contentsOf: URL(fileURLWithPath: fixture))
    var resigned = 0
    for offset in stride(from: Int(slots.offset), to: Int(slots.offset) + Int(slots.size), by: 8) {
        let range = offset..<offset + 8
        let word = data.subdata(in: range).withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }
        // Authenticated (bit 63) binds (bit 62) only.
        guard word >> 62 == 0b11 else { continue }
        let changed = (word & ~(UInt64(0xffff) << 32)) | (UInt64(7) << 32)
        withUnsafeBytes(of: changed.littleEndian) { data.replaceSubrange(range, with: $0) }
        resigned += 1
    }
    try #require(resigned >= 2, "no authenticated bind found to re-sign")
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("swiftdc-auth-slot-\(UUID().uuidString).dylib")
    try data.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    let text = try await kept(in: url.path)
    #expect(text.contains("objc_retain("), Comment(rawValue: text))
    #expect(!text.contains("runtime call hidden"), Comment(rawValue: text))
}
