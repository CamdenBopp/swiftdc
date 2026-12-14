import Foundation
import Testing
@testable import SwiftDecompilerCore

/// cxxlife.cpp's `callSecond(const BaseB *b)` is `ldr x8, [x0]; ldr x1,
/// [x8]; br x1`: a jump through word 0 of the vtable of the object it was
/// handed. It read `indirect_jump(?)`. The class is in the function's own
/// name and its vtable is in the image, so the member declared at that
/// word is known; the override that runs is not.

/// `vtable for BaseB` at 0x4090: offset-to-top, type info (0x40b8), then
/// `second`, the complete destructor and the deleting one.
private func member(
    function: String = "__Z10callSecondPK5BaseB",
    target: AbstractValue? = .loadedFrom(.loadedFrom(.argument(0), offset: 0), offset: 0),
    symbols: [String: UInt64] = ["__ZTV5BaseB": 0x4090, "__ZTI5BaseB": 0x40b8],
    words: [UInt64: UInt64] = [0x4098: 0x40b8, 0x40a0: 0x928, 0x40a8: 0x934, 0x40b0: 0x938],
    names: [UInt64: String] = [0x928: "_ZNK5BaseB6secondEv", 0x934: "_ZN5BaseBD1Ev", 0x938: "_ZN5BaseBD0Ev"]
) -> String? {
    Disassembler.cxxVirtualMember(
        function: function, target: target,
        symbolAddress: { symbols[$0] },
        hasSymbol: { range in symbols.values.contains(where: range.contains) },
        pointer: { words[$0] }, name: { names[$0] })
}

@Test func aVtableWordNamesTheMemberItsClassDeclares() {
    #expect(member() == "virtual BaseB::second() const")
    #expect(member(target: .loadedFrom(.loadedFrom(.argument(0), offset: 0), offset: 0x10)) == "virtual BaseB::~BaseB()")
}

@Test func aVtableWordIsNamedOnlyThroughTheFirstArgumentsFirstWord() {
    // Another argument's object, a word of the object that is not its
    // first, an odd or negative offset, and a target that is no such load.
    #expect(member(target: .loadedFrom(.loadedFrom(.argument(1), offset: 0), offset: 0)) == nil)
    #expect(member(target: .loadedFrom(.loadedFrom(.argument(0), offset: 8), offset: 0)) == nil)
    #expect(member(
        target: .loadedFrom(.loadedFrom(.argument(0), offset: 0), offset: 4),
        words: [0x4098: 0x40b8, 0x40a4: 0x928]) == nil)
    #expect(member(target: .loadedFrom(.loadedFrom(.argument(0), offset: 0), offset: -8)) == nil)
    #expect(member(target: .loadedFrom(.argument(0), offset: 0)) == nil)
    #expect(member(target: nil) == nil)
}

@Test func aVtableWordIsNamedOnlyWhereTheTableIsProven() {
    // No vtable or no type info in the image (`Table`, a plain struct).
    #expect(member(symbols: ["__ZTI5BaseB": 0x40b8]) == nil)
    #expect(member(symbols: ["__ZTV5BaseB": 0x4090]) == nil)
    // The second word is not the class's type info: a virtual base puts
    // an offset there.
    #expect(member(words: [0x4098: 0, 0x40a0: 0x928]) == nil)
    #expect(member(words: [0x40a0: 0x928]) == nil)
    // Another symbol begins at or before the word read: the word is the
    // next object's, not this table's.
    #expect(member(symbols: ["__ZTV5BaseB": 0x4090, "__ZTI5BaseB": 0x40b8, "__ZTV4Next": 0x40a0]) == nil)
    #expect(member(
        target: .loadedFrom(.loadedFrom(.argument(0), offset: 0), offset: 0x18),
        words: [0x4098: 0x40b8, 0x40b8: 0x928]) == nil)
    // The word holds nothing named, or a function that is no member of
    // the class (`__cxa_pure_virtual`).
    #expect(member(words: [0x4098: 0x40b8]) == nil)
    #expect(member(names: [:]) == nil)
    #expect(member(names: [0x928: "___cxa_pure_virtual"]) == nil)
    #expect(member(names: [0x928: "_ZNK5Other6secondEv"]) == nil)
}

@Test func onlyAFreeFunctionsFirstParameterNamesTheClass() {
    #expect(ItaniumName.firstParameterClass(ofFreeFunction: "_Z10callSecondPK5BaseB") == "BaseB")
    #expect(ItaniumName.firstParameterClass(ofFreeFunction: "_Z8destroyBP5BaseB") == "BaseB")
    // A member function: its first register is `this` only if it is not
    // static, which the name does not say.
    #expect(ItaniumName.firstParameterClass(ofFreeFunction: "_ZN4Both4takeEPK5BaseB") == nil)
    // A pointer to a pointer, a pointer to no class, a reference, a
    // value, and no parameter at all.
    #expect(ItaniumName.firstParameterClass(ofFreeFunction: "_Z8callSlotPKPKl") == nil)
    #expect(ItaniumName.firstParameterClass(ofFreeFunction: "_Z4takePKl") == nil)
    #expect(ItaniumName.firstParameterClass(ofFreeFunction: "_Z4takePv") == nil)
    #expect(ItaniumName.firstParameterClass(ofFreeFunction: "_Z4takeRK5BaseB") == nil)
    #expect(ItaniumName.firstParameterClass(ofFreeFunction: "_Z8useOwned5Owned") == nil)
    #expect(ItaniumName.firstParameterClass(ofFreeFunction: "_Z4takev") == nil)
    // A nested class has no `_ZTV<n><name>` of this spelling.
    #expect(ItaniumName.firstParameterClass(ofFreeFunction: "_Z4takePKN5Outer5InnerE") == nil)
    // Only the first parameter.
    #expect(ItaniumName.firstParameterClass(ofFreeFunction: "_Z4takelPK5BaseB") == nil)
    #expect(member(function: "__Z4takelPK5BaseB") == nil)
    // Not a C++ symbol.
    #expect(member(function: "_call_second") == nil)
}

@Test(arguments: ["libCxxLifeUse.O.dylib", "libCxxLifeUse.Onone.dylib"])
func aJumpThroughAVtableNamesTheDeclaredMemberIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func text(_ symbol: String) throws -> String {
        try #require(functions.first { $0.symbol == symbol }, "\(symbol)").renderStructured()
    }
    #expect(try text("__Z10callSecondPK5BaseB").contains("indirect_jump(virtual BaseB::second() const)"))
    // `delete b`: the deleting destructor, two words on.
    #expect(try text("__Z8destroyBP5BaseB").contains("indirect_jump(virtual BaseB::~BaseB())"))
    // A table of function pointers in a struct with no vtable, and a
    // pointer to no class: the same two loads and a jump.
    #expect(try text("__Z9callTablePK5Table").contains("indirect_jump(?)"))
    #expect(try text("__Z8callSlotPKPKl").contains("indirect_jump(?)"))
}

/// `callSecondPlus(const BaseB *b)` is `b->second() + 1`: `ldr x8, [x0];
/// ldr x8, [x8]; blr x8`, a call through the same vtable word. It read
/// `/* unresolved call */ indirect_call(?, recovered_args: […])`.
@Test func aCallThroughAVtableWordNamesTheDeclaredMemberIfPresent() async throws {
    for level in ["O", "Onone"] {
        let path = "Fixtures/Sample/libCxxLifeUse.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        let plus = try #require(functions.first { $0.symbol == "__Z14callSecondPlusPK5BaseB" }, "\(level)")
        let call = try #require(plus.instructions.first { $0.controlFlow == .call }, "\(level)")
        #expect(call.virtualCallTarget == "virtual BaseB::second() const", "\(level)")
        #expect(plus.renderStructured().contains("indirect_call(virtual BaseB::second() const, recovered_args: ["),
                "\(level): \(plus.renderStructured())")
        #expect(!plus.renderStructured().contains("unresolved call"), "\(level)")
        // The jump form keeps its own note and takes no call target.
        let jump = try #require(functions.first { $0.symbol == "__Z10callSecondPK5BaseB" }, "\(level)")
        #expect(jump.instructions.allSatisfy { $0.virtualCallTarget == nil }, "\(level)")
        // A call through a table that is no vtable names nothing.
        for function in functions where function.symbol != plus.symbol {
            #expect(function.instructions.allSatisfy { $0.virtualCallTarget == nil }, "\(level) \(function.symbol)")
        }
    }
}
