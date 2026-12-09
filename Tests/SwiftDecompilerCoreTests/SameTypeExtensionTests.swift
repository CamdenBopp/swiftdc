import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A method of a constrained extension of a generic struct takes Self's
/// metadata after its formals only while Self stays address-only. A
/// same-type requirement (`extension Wrap where T == Int`) makes Self the
/// concrete, loadable Wrap<Int>, passed directly with no metadata, and a
/// class-bound one (`T: AnyObject`, a class-only protocol, a superclass)
/// makes Wrap<T> one pointer, passed directly with the metadata after it.
/// -O `double()` rendered `return (type metadata for Self << 1)` for
/// `self.v << 1` (sametypeext.swift; the Ghidra re-score at 73a8eaaf found
/// it in packs g2).
@Test func aConcreteOrClassBoundExtensionsSelfIsNoMetadataIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libSameTypeExt.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else { return }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func render(_ method: String) -> String? {
            functions.first { $0.displayName.hasPrefix("(extension in SameTypeExt):") && $0.displayName.contains(".\(method)(") }?
                .renderStructured()
        }
        let declined = level == "Onone"
            ? ["double", "plus", "same", "sameCQ", "sameBase"] : ["double", "plus", "same"]
        for method in declined {
            let text = try #require(render(method), "\(method) \(level)")
            #expect(!text.contains("type metadata for Self"), "\(level) \(method): \(text)")
        }
        if level == "Onone" {
            for method in ["same", "sameCQ", "sameBase"] {
                let text = try #require(render(method))
                #expect(text.contains("infix(?, arg0)"), "\(method): \(text)")
            }
        }
        // Controls: a conformance to a protocol that is not class-bound,
        // in-image or the standard library's, keeps Self's metadata.
        let viaQ = try #require(render("viaQ"), "viaQ \(level)")
        #expect(viaQ.contains("SameTypeExt.Q requirement 0 (method) witness for A(self: self"), "\(level): \(viaQ)")
        let eq = try #require(render("eq"), "eq \(level)")
        #expect(eq.contains("infix(self: type metadata for A"), "\(level): \(eq)")
    }
}

@Test func onlyAConformanceRequirementLeavesAStructMethodPlain() {
    let protocols = Disassembler.plainStructMethodProtocols
    #expect(protocols("_$s11SameTypeExt4WrapVA2A1QRzlE4viaQSiyF") == ["SameTypeExt.Q"])
    #expect(protocols("_$s11SameTypeExt4WrapVAASQRzlE2eqySbxF") == ["Swift.Equatable"])
    #expect(protocols("_$s11SameTypeExt4WrapVA2A2CQRzlE04sameE0ySbyXlF") == ["SameTypeExt.CQ"])
    #expect(protocols("_$s11SameTypeExt4WrapVAASiRszlE6doubleSiyF") == nil)
    #expect(protocols("_$s11SameTypeExt4WrapVAARlzClE4sameySbyXlF") == nil)
    #expect(protocols("_$s11SameTypeExt4WrapVA2A4BaseCRbzlE04sameE0ySbyXlF") == nil)
}
