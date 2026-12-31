import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A function that returns in x0 a word it just loaded from a frame slot
/// returns what the slot holds, whoever wrote it. `construct` in
/// cxxlifeuse.swift is `bl Made::Made; ldr x0, [sp, #8]; ret`: the
/// constructor wrote the slot through the address it was given, and the
/// result read `return ?`.

private func blocks(_ words: [UInt32]) throws -> [BasicBlock] {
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

private let loadX0: UInt32 = 0xf94007e0        // ldr x0, [sp, #8]
private let loadX1: UInt32 = 0xf94007e1        // ldr x1, [sp, #8]
private let storeX1: UInt32 = 0xf90007e1       // str x1, [sp, #8]
private let movX0One: UInt32 = 0xd2800020      // mov x0, #1
private let movX0X1: UInt32 = 0xaa0103e0       // mov x0, x1
private let restore: UInt32 = 0xa9417bfd       // ldp x29, x30, [sp, #0x10]
private let pop: UInt32 = 0x910083ff           // add sp, sp, #0x20
private let call: UInt32 = 0x940003ff          // bl
private let ret: UInt32 = 0xd65f03c0

private func exits(_ words: [UInt32], reads: [UInt64: Int64] = [0x1004: -0x18], object: Int64? = -0x18) throws -> [UInt64: Int64] {
    Disassembler.frameWordExits(in: try blocks(words), reads: reads, constructed: { _ in object })
}

@Test func aSlotWordIsTheExitOnlyRightAfterItsConstructor() throws {
    // bl ctor; ldr x0, [slot]; ret
    #expect(try exits([call, loadX0, ret]) == [0x1008: -0x18])
    // The frame teardown reads memory and moves sp: the slot is unchanged.
    #expect(try exits([call, loadX0, restore, pop, ret]) == [0x1010: -0x18])
    // A later word of the object.
    #expect(try exits([call, loadX0, ret], reads: [0x1004: -0x10]) == [0x1008: -0x10])
    // A slot below the object is another local.
    #expect(try exits([call, loadX0, ret], reads: [0x1004: -0x20]).isEmpty)
    // The call before the load is not a constructor.
    #expect(try exits([call, loadX0, ret], object: nil).isEmpty)
    // No call at all: nothing says who wrote the slot.
    #expect(try exits([loadX0, ret], reads: [0x1000: -0x18]).isEmpty)
    // A store after the load, or between the constructor and the load,
    // may be to the slot.
    #expect(try exits([call, loadX0, storeX1, ret]).isEmpty)
    #expect(try exits([call, storeX1, loadX0, ret], reads: [0x1008: -0x18]).isEmpty)
    // x0 was written again.
    #expect(try exits([call, loadX0, movX0One, ret]).isEmpty)
    // The load was of another register, copied later: the copy is not
    // followed back.
    #expect(try exits([call, loadX1, movX0X1, ret]).isEmpty)
    // No load recorded there.
    #expect(try exits([call, loadX0, ret], reads: [:]).isEmpty)
    // The load is in another block: bl; ldr; cbz x1, +8; (nop); ret.
    #expect(try exits([call, loadX0, 0xb4000041, 0xd503201f, ret]).isEmpty)
}

@Test func onlyACompleteConstructorBuildsAnObject() {
    #expect(ItaniumName.isCompleteConstructor("_ZN4MadeC1El"))
    #expect(ItaniumName.isCompleteConstructor("_ZN5OwnedC1ERKS_"))
    #expect(!ItaniumName.isCompleteConstructor("_ZN4MadeC2El"))      // base object
    #expect(!ItaniumName.isCompleteConstructor("_ZN5OwnedD1Ev"))     // destructor
    #expect(!ItaniumName.isCompleteConstructor("_Z8makePairl"))      // free function
    #expect(!ItaniumName.isCompleteConstructor("_ZN7Counter4plusEl")) // member
    #expect(!ItaniumName.isCompleteConstructor("frame_escape_stash"))
    // A class named `C1E`: its member and its destructor carry the
    // constructor's marker in their names.
    #expect(!ItaniumName.isCompleteConstructor("_ZN3C1E4plusEl"))
    #expect(!ItaniumName.isCompleteConstructor("_ZN3C1ED1Ev"))
}

@Test func onlyAConstructorGivenAFrameAddressConstructsThere() {
    let slot: [AbstractValue] = [.frame(-0x18), .argument(0)]
    #expect(Disassembler.constructedObject(callee: "_ZN4MadeC1El", arguments: slot) == -0x18)
    // An ordinary callee given the address may write anything there.
    #expect(Disassembler.constructedObject(callee: "_Z6refillP4Made", arguments: slot) == nil)
    #expect(Disassembler.constructedObject(callee: nil, arguments: slot) == nil)
    // The object is the first argument, and must be in this frame.
    #expect(Disassembler.constructedObject(callee: "_ZN4MadeC1El", arguments: [.argument(0), .frame(-0x18)]) == nil)
    #expect(Disassembler.constructedObject(callee: "_ZN4MadeC1El", arguments: nil) == nil)
}

@Test func aSlotWordIsAResultOnlyInX0() {
    #expect(Disassembler.frameWordResult(in: .integer, slot: -0x18) == -0x18)
    #expect(Disassembler.frameWordResult(in: .floating, slot: -0x18) == nil)
    #expect(Disassembler.frameWordResult(in: .integer, slot: nil) == nil)
}

private func body(_ image: String, _ name: String) async throws -> [String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix(name) }, "\(name)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }
}

@Test func aConstructedSlotIsReadBackIfPresent() async throws {
    guard let construct = try await body("libCxxLifeUse.O.dylib", "CxxLifeUse.construct(") else { return }
    #expect(construct == ["Made::Made(local_18, arg0)", "return mem64[local_18]"], "\(construct)")
    // `owned` loads its field before the destructor call and returns the
    // saved copy: nothing here follows a copy back to its load.
    // The last call before the load is `refill`, given the slot's
    // address: not a constructor.
    let refilled = try #require(try await body("libCxxLifeUse.O.dylib", "CxxLifeUse.refilled("))
    #expect(refilled.contains("return ?") && !refilled.contains { $0.contains("mem64[") }, "\(refilled)")
    // A four-byte field is not the slot's whole word.
    let tiny = try #require(try await body("libCxxLifeUse.O.dylib", "CxxLifeUse.constructTiny("))
    #expect(tiny.last == "return ?", "\(tiny)")
    let owned = try #require(try await body("libCxxLifeUse.O.dylib", "CxxLifeUse.owned("))
    #expect(owned.last == "return ?", "\(owned)")
}

/// frameescape: a slot whose address an ordinary callee stashed and
/// another call wrote through stays unsaid. It is as true a read, and 16
/// guards pin `return ?` there as their proof of a decline.
@Test func aSlotAnOrdinaryCalleeWroteStaysUnsaidIfPresent() async throws {
    guard let persists = try await body("libFrameEscapeControls.dylib", "FrameEscape.callPersists(") else { return }
    // The store of 7 comes after the slot's address was given away, so it
    // is printed though the function loads the slot back.
    #expect(persists == ["frame_escape_stash(local_18)", "mem64[local_18] = 7", "frame_escape_write_stashed()", "return ?"],
            "\(persists)")
}
