import Foundation
import Testing
@testable import SwiftDecompilerCore
import Ccapstone

private let enumSelfImages = ["Onone", "O", "Osize"].map { "Fixtures/Sample/libEnumSelf.\($0).dylib" }

/// enumself.swift at every level: a nonmutating method reads its formals
/// and then `self`, the tag, which names the case it is compared with.
@Test func anEnumMethodReadsItsTagAfterItsFormalsIfPresent() async throws {
    for path in enumSelfImages {
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String) throws -> String {
            try #require(functions.first { $0.displayName.hasPrefix("EnumSelf.\(name)") }).renderStructured()
        }
        let optimized = !path.contains("Onone")
        // 1 for .one, else 2.
        #expect(try body("Mode.weight.getter").contains("return ((self != EnumSelf.Mode.one) ? 2 : 1)"))
        // a * 5 for .one, else a + 9.
        let scale = try body("Mode.scale(")
        #expect(scale.contains(optimized
            ? "return ((self == EnumSelf.Mode.one) ? (arg0 + (arg0 << 2)) : (arg0 + 9))"
            : "return ((self != EnumSelf.Mode.one) ? (arg0 + 9) : (5 * arg0))"), Comment(rawValue: scale))
        // a - b for .three, else a + b: self is the third register.
        let mix = try body("Mode.mix(")
        #expect(mix.contains(optimized
            ? "return (((self == EnumSelf.Mode.three) ? -arg1 : arg1) + arg0)"
            : "return ((self != EnumSelf.Mode.three) ? (arg0 + arg1) : (arg0 - arg1))"), Comment(rawValue: mix))
        // .two after .one, else .three.
        #expect(try body("Mode.next(").contains(
            "return ((self != EnumSelf.Mode.one) ? EnumSelf.Mode.three : EnumSelf.Mode.two)"))
        // Mutating, unread and one-case selves name no register `self`.
        for name in ["Mode.advance(", "Mode.ignore(", "Solo.bump("] {
            let text = try body(name)
            #expect(!text.contains("self"), Comment(rawValue: text))
        }
        #expect(try body("Mode.ignore(").contains("return (arg0 + 21)"))
        #expect(try body("Solo.bump(").contains("return (arg0 + 31)"))
    }
}

/// The placement on its own, over `scale`'s body (`add x8, x0, #9; add x9,
/// x0, x0, lsl #2; tst w1, #0xff; csel; ret`): what proves it and what
/// declines it.
@Test func anEnumSelfRegisterNeedsItsProofIfPresent() async throws {
    let path = "Fixtures/Sample/libEnumSelf.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let scale = try #require(functions.first { $0.displayName.hasPrefix("EnumSelf.Mode.scale(") })
    func function(_ prefix: String) throws -> DisassembledFunction {
        try #require(functions.first { $0.displayName.hasPrefix(prefix) }, "no \(prefix)")
    }
    let cases = EnumCaseIndex.build(in: try BinaryLoader.load(path: path))
    // Each name over `scale`'s body, so only the name and the index differ.
    func seeds(_ prefix: String, _ instructions: [Instruction]? = nil, _ index: EnumCaseIndex? = nil) throws -> [String: AbstractValue]? {
        let named = try function(prefix).replacingInstructions(instructions ?? scale.instructions)
        return Disassembler.swiftEnumValueSelf(of: named, enumCaseIndex: index ?? cases)?.seeded
    }
    let placed: [String: AbstractValue] = ["x0": .argument(0), "x1": .selfFieldValue(offset: 0)]
    #expect(try seeds("EnumSelf.Mode.scale(") == placed)
    // No formal: the tag is x0, which this body reads first.
    #expect(try seeds("EnumSelf.Mode.weight.getter") == ["x0": .selfFieldValue(offset: 0)])
    // Two formals put self in x2, which this body never reads.
    #expect(try seeds("EnumSelf.Mode.mix(") == nil)
    // A static member takes no tag after its formals.
    #expect(try seeds("static EnumSelf.Mode.__derived_enum_equals(") == nil)
    // A one-case enum has no register, and a resilient enum is passed by
    // address.
    #expect(try seeds("EnumSelf.Solo.bump(") == nil)
    let resilient = EnumCaseIndex(byName: ["Mode": ["one", "two", "three"]],
                                  byQualifiedName: ["EnumSelf.Mode": ["one", "two", "three"]],
                                  resilientEnums: ["EnumSelf.Mode"])
    #expect(try seeds("EnumSelf.Mode.scale(", nil, resilient) == nil)
    let known = EnumCaseIndex(byName: ["Mode": ["one", "two", "three"]],
                              byQualifiedName: ["EnumSelf.Mode": ["one", "two", "three"]])
    #expect(try seeds("EnumSelf.Mode.scale(", nil, known) == placed)
    // A setter's first register is its new value, and an async method is
    // not laid out here.
    #expect(try seeds("EnumSelf.Mode.level.setter") == nil)
    #expect(try seeds("EnumSelf.Mode.later(") == nil)
    // A Double is d0 and leaves x0 to self, which `weight`'s body reads.
    let weight = try function("EnumSelf.Mode.weight.getter").instructions
    #expect(try seeds("EnumSelf.Mode.sign(", weight) == ["v0": .argument(0), "x0": .selfFieldValue(offset: 0)])
    // A formal that is not one scalar register.
    #expect(try seeds("EnumSelf.Mode.named(") == nil)
    // `ldrb w8, [x20]` first: self is behind x20, a mutating method.
    let engine = try #require(CapstoneEngine())
    let load = try #require(engine.disassemble(withUnsafeBytes(of: UInt32(0x3940_0288).littleEndian) { Data($0) },
                                               address: scale.startAddress - 4).first)
    #expect(load.text.contains("[x20"))
    let behind = [Instruction(address: load.address, text: load.text, controlFlow: load.controlFlow,
                              branchTarget: load.branchTarget, detail: load.detail)] + scale.instructions
    #expect(try seeds("EnumSelf.Mode.scale(", behind) == nil)
}
