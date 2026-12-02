import Foundation
import Testing
@testable import SwiftDecompilerCore

private func structured(_ path: String) async throws -> [String: String] {
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return Dictionary(functions.map { ($0.displayName, $0.renderStructured()) }, uniquingKeysWith: { a, _ in a })
}

/// `[[arg - 8] + k]` called with the same argument where the witness takes
/// its metadata is that argument's value witness k (`valueWitnessCall`).
/// The same loads with another argument passed as the metadata, or a load
/// at `-16`, prove nothing and stay unresolved.
@Test func aValueWitnessThroughArgumentMetadataIsNamedIfPresent() async throws {
    let path = "Fixtures/Sample/libValueWitnessArgs.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let text = try await structured(path)
    #expect(text["_vwDestroy"]?.contains("destroy value witness for arg1(arg0, arg1)") == true, "\(text["_vwDestroy"] ?? "")")
    for name in ["_vwOtherMetadata", "_vwNotTheTable"] {
        #expect(text[name]?.contains("value witness") == false, "\(name)")
        #expect(text[name]?.contains("unresolved call") == true, "\(name)")
    }
}

/// A stripped generic function the optimizer never specialized receives
/// its metadata as an argument: `assignCopy` destroys `a`, and
/// `duplicate` copies `x` into a temporary and takes it into `box`.
@Test func aStrippedGenericFunctionsValueWitnessesAreNamedIfPresent() async throws {
    let path = "Fixtures/Sample/libArgumentWitness.stripped.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let all = try await structured(path).values.joined(separator: "\n")
    // Named for an operation, still not an address: unresolved dispatch.
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let graph = CallGraph(functions: functions)
    #expect(graph.unresolvedCallSites == 3 && graph.externalCallSites == 1)
    #expect(all.contains("destroy value witness for arg2(arg0, arg2)"))
    #expect(all.contains("initializeWithCopy value witness for arg2(buffer0, arg0, arg2)"))
    #expect(all.contains("initializeWithTake value witness for arg2(arg1, buffer0, arg2)"))
}

/// An enum's three witnesses follow its size, stride, flags and extra
/// inhabitant count (`+0x58`). Only an enum's table has them, and an
/// incoming argument's metadata has no nominal kind: passing it back as the
/// last operand proves which type the call is for, never that the type is
/// an enum. So no call through those words of an argument's table is
/// named, with the metadata passed back (`_vwEnumTag`, `_vwInjectTag`) or
/// without (`_vwEnumTagOther`).
@Test func anEnumSlotOfAnArgumentsTableStaysUnresolvedIfPresent() async throws {
    let path = "Fixtures/Sample/libValueWitnessArgs.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let text = try await structured(path)
    for name in ["_vwEnumTag", "_vwInjectTag", "_vwEnumTagOther"] {
        #expect(text[name]?.contains("unresolved call") == true, "\(name): \(text[name] ?? "")")
        #expect(text[name]?.contains("value witness") == false, "\(name)")
    }
}

/// The same rule for metadata the loader binds: an enum slot read through
/// `Swift.Int`'s table, called with another register as T, is no witness
/// call anything proves.
@Test func anEnumSlotWithoutItsMetadataStaysUnresolvedIfPresent() async throws {
    let path = "Fixtures/Sample/libVoidWitness.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let text = try await structured(path)
    #expect(text["_vwEnumSlotOther"]?.contains("unresolved call") == true, "\(text["_vwEnumSlotOther"] ?? "")")
    #expect(text["_vwEnumSlotOther"]?.contains("value witness") == false)
}

/// An associated type's metadata comes from swift_getAssociatedTypeWitness
/// with the associated type's descriptor, and its value witnesses are named
/// for that associated type of the conforming type: `A.Element` where a
/// signature names A, `arg1.Element` stripped. A call that does not pass
/// the metadata back stays unresolved.
@Test func anAssociatedTypesValueWitnessIsNamedIfPresent() async throws {
    let named = "Fixtures/Sample/libAssociatedWitness.dylib", stripped = "Fixtures/Sample/libAssociatedWitness.stripped.dylib"
    let asm = "Fixtures/Sample/libVoidWitness.dylib"
    guard [named, stripped, asm].allSatisfy(FileManager.default.fileExists(atPath:)) else { return }
    // countAll sizes four stack buffers from types' runtime sizes. Each
    // `___chkstk_darwin` probe proves its allocation moved sp down, so the
    // witness tables it spills in the fixed frame survive its calls.
    let withSymbols = try await structured(named).values.joined(separator: "\n")
    for witness in ["destroy value witness for A.Iterator(", "destroy value witness for A.Element(",
                    "initializeWithTake value witness for A.Element("] {
        #expect(withSymbols.contains(witness), "\(witness)")
    }
    // Stripped, the third buffer's size is read from the argument
    // metadata's value-witness table (`[[arg1 - 8] + 0x40]`); followed, it is
    // the probed size, so the same witnesses are named, for arg1.
    let bare = try await structured(stripped).values.joined(separator: "\n")
    for witness in ["destroy value witness for arg1.Iterator(", "destroy value witness for arg1.Element(",
                    "initializeWithTake value witness for arg1.Element("] {
        #expect(bare.contains(witness), "\(witness)")
    }
    #expect(!bare.contains(" value witness for ?."))
    let text = try await structured(asm)
    #expect(text["_vwAssocDestroy"]?.contains("destroy value witness for arg6.Element(") == true, "\(text["_vwAssocDestroy"] ?? "")")
    #expect(text["_vwAssocOther"]?.contains("unresolved call") == true)
    #expect(text["_vwAssocOther"]?.contains("value witness") == false)
}
