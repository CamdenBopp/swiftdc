import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A function with no signature that ends in a branch to another returns
/// what that one leaves in x0. The exit after such a tail call said so
/// (`return // x0 = ?`) only for a C callee; after a Swift function that
/// declares a result the call stood alone and read as a call whose
/// result is dropped.

@Test func aSwiftCalleeThatDeclaresAResultMayLeaveOne() {
    #expect(ControlFlowStructure.resultMayBeAValue("CDeclTail.double(Swift.Int32) -> Swift.Int32"))
    #expect(ControlFlowStructure.resultMayBeAValue("M.name() -> Swift.String"))
    #expect(!ControlFlowStructure.resultMayBeAValue("CDeclTail.store(Swift.Int32) -> ()"))
    #expect(!ControlFlowStructure.resultMayBeAValue("M.fail() -> Swift.Never"))
}

/// cdecltail.swift: `_cdt_double: b CDeclTail.double(Int32) -> Int32` and
/// `_cdt_store: b CDeclTail.store(Int32) -> ()`.
@Test(arguments: [false, true])
func aCEntryPointReturnsWhatItsSwiftFunctionDoesIfPresent(pseudo: Bool) async throws {
    let path = "Fixtures/Sample/libCDeclTail.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func lines(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName == name })
        return (pseudo ? function.renderPseudo() : function.renderStructured()).components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
    #expect(try lines("_cdt_double") == ["_cdt_double {", "CDeclTail.double(?)", "return // x0 = ?", "}"])
    #expect(try lines("_cdt_store") == ["_cdt_store {", "CDeclTail.store(?)", "}"])
}
