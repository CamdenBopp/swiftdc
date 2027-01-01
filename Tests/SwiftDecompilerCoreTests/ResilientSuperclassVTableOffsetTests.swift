import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A class with a resilient superclass has a vtable offset that counts
/// from the start of its own members, not from the metadata address
/// point (foreignsuper.swift). Read as a metadata offset, `class Enc:
/// JSONEncoder`'s offset of two words put `other.setter` at 0x30, the
/// InstanceSize word, and `Enc.__allocating_init` read
/// `swift_allocObject(Self, (ForeignSuper.Enc.other.setter : Swift.Int &
/// 0xffffffff), ?)`; `GEnc.__deallocating_deinit` read
/// `swift_deallocClassInstance(self, (ForeignSuper.GEnc.mine() -> A &
/// 0xffffffff), ?)`.

@Test func aVTableSlotHasAMetadataOffsetOnlyWithoutAResilientSuperclass() {
    // `Vec.x.getter`: slot 0 of a vtable that begins at word 12.
    #expect(VTableIndex.slotByteOffset(vTableOffset: 12, slot: 0, hasResilientSuperclass: false) == 0x60)
    #expect(VTableIndex.slotByteOffset(vTableOffset: 10, slot: 3, hasResilientSuperclass: false) == 0x68)
    #expect(VTableIndex.slotByteOffset(vTableOffset: 12, slot: 0, hasResilientSuperclass: true) == nil)
    // Enc's header: two words past the start of its own members.
    #expect(VTableIndex.slotByteOffset(vTableOffset: 2, slot: 4, hasResilientSuperclass: true) == nil)
}

@Test func aClassUnderAResilientSuperclassHasNoIndexedSlotIfPresent() throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libForeignSuper.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let index = VTableIndex.build(in: try BinaryLoader.load(path: path))
        let offsets = Array(stride(from: 0, to: 0x400, by: 8))
        for type in ["Enc", "GEnc"] {
            #expect(offsets.allSatisfy { index.methodAddress(type: type, offset: $0) == nil }, "\(type) \(level)")
            #expect(index.methodAddresses(type: type).isEmpty, "\(type) \(level)")
        }
        // The control has no superclass: its slots are where they were.
        #expect(index.methodAddresses(type: "Plain").count >= 5, "Plain \(level)")
        #expect(offsets.contains { index.methodAddress(type: "Plain", offset: $0) != nil }, "Plain \(level)")
    }
}

@Test func aMetadataHeaderWordUnderAResilientSuperclassIsNoMethodIfPresent() async throws {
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
            // `ldr x8, [x0]; ldr w1, [x8, #0x30]`: the instance size.
            let dealloc = try body("GEnc.__deallocating_deinit", flat: flat)
            #expect(dealloc.contains("swift_deallocClassInstance(self, "), Comment(rawValue: dealloc))
            #expect(!dealloc.contains("GEnc.mine"), Comment(rawValue: dealloc))
            // `ldr w1, [x20, #0x30]`, with the metatype in x20. At -Osize
            // the allocation is outlined and the word is not shown.
            let allocating = try body("Enc.__allocating_init()", flat: flat)
            #expect(!allocating.contains("other.setter"), Comment(rawValue: allocating))
            if level != "Osize" {
                #expect(allocating.contains("swift_allocObject(Self, "), Comment(rawValue: allocating))
            }
            // The control dispatches through its own slot as before.
            let plain = try body("Plain.callTwo()", flat: flat)
            #expect(plain.contains("return self.two()"), Comment(rawValue: plain))
        }
    }
}
