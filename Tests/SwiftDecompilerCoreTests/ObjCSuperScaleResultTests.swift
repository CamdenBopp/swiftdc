import Foundation
import Testing
@testable import SwiftDecompilerCore

@Test(arguments: ["O0", "O2", "Os"])
func aProvenSuperScalarResultSurvivesSDKSelectorVetoIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libObjCSuperScale.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: "fromSuper")
    }
    let view = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(view.contains("return ([super scale] + 1.0)"), "\(level):\n\(view)")
}

@Test func superScalarProofRequiresBoundHeaderAndExactClassSlot() {
    #expect(ValueTracer.objcSuperHeaderOffset(
        bound: true, callee: "objc_msgSendSuper2", address: .frame(-32)) == -32)
    #expect(ValueTracer.objcSuperHeaderOffset(
        bound: false, callee: "objc_msgSendSuper2", address: .frame(-32)) == nil)
    #expect(ValueTracer.objcSuperHeaderOffset(
        bound: true, callee: "objc_msgSendSuper", address: .frame(-32)) == nil)
    #expect(ValueTracer.objcSuperHeaderOffset(
        bound: true, callee: "objc_msgSendSuper2", address: .address(0x1000)) == nil)
    #expect(ValueTracer.objcSuperHeaderOffset(
        bound: true, callee: "objc_msgSendSuper2", address: .frame(Int64.max)) == nil)
    #expect(ValueTracer.objcSuperHeaderClass(
        receiver: .selfPointer, searchClass: .loaded(0x1000), resolve: { _ in "Base" }) == "Base")
    #expect(ValueTracer.objcSuperHeaderClass(
        receiver: .argument(0), searchClass: .loaded(0x1000), resolve: { _ in "Base" }) == nil)
    #expect(ValueTracer.objcSuperHeaderClass(
        receiver: .selfPointer, searchClass: .loaded(0x1000), resolve: { _ in nil }) == nil)
    #expect(Disassembler.superclassForObjCSuperHeader(
        searchClass: .loaded(0x1000), searchSlots: [0x1000], superclass: "Base") == "Base")
    #expect(Disassembler.superclassForObjCSuperHeader(
        searchClass: .loaded(0x2000), searchSlots: [0x1000], superclass: "Base") == nil)
    #expect(Disassembler.superclassForObjCSuperHeader(
        searchClass: .address(0x1000), searchSlots: [0x1000], superclass: "Base") == nil)
    #expect(Disassembler.uniqueObjCClassObject(
        named: "Child", in: [0x1000: "Child", 0x2000: "Child"]) == nil)
}

@Test(arguments: ["O0", "O2", "Os"])
func anAggregateOrUnindexedSuperclassDoesNotNameAWholeScalarIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libObjCSuperScale.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    for method in ["fromAggregateSuper", "fromExternalSuper"] {
        let functions = try await withStableDependencies {
            try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: method)
        }
        let view = functions.map { $0.renderStructured() }.joined(separator: "\n")
        #expect(view.contains("return (? + 1.0)"), "\(level) \(method):\n\(view)")
        #expect(!view.contains("return ([super scale] + 1.0)"), "\(level) \(method):\n\(view)")
    }
}
