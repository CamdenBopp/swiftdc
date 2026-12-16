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

/// The send says its receiver and where the search starts, so the two
/// words built for it on the frame are not statements: at -O2 the method
/// read `mem64[local_20] = self; mem64[local_20 + 0x8] = x8` before the
/// send, and at -O0 `mem64[local_38] = self`.
@Test(arguments: ["O0", "O2", "Os"])
func aProvenSuperSendDoesNotPrintItsPairIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libObjCSuperScale.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: "CSScaleChild fromSuper")
    }
    let method = try #require(functions.first)
    for view in [method.renderStructured(), method.renderPseudo()] {
        let body = view.components(separatedBy: "\n").dropFirst().dropLast()
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.hasPrefix("//") }
        #expect(body == ["return ([super scale] + 1.0)"], "\(level): \(body)")
    }
    // The audit explains each of the pair's stores by the send, whether
    // one `stp` or two `str`: none is counted as given to a callee.
    let report = try await withStableDependencies { try await AuditReport.audit(machO: try BinaryLoader.loadMachO(path: path)) }
    #expect(report.stores["frame objc-super-pair", default: 0] == (level == "O0" ? 6 : 3), "\(level): \(report.stores)")
    #expect(report.stores["address", default: 0] == 0, "\(level): \(report.stores)")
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
