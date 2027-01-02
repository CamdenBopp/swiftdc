import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A closure called from another function is named with its owner, and an
/// owner that is a variable prints its type. Cut at the type's arrow, the
/// closure in the initializer of `let fnGlobal: (Int) -> Int` read `closure
/// #1 in variable initialization expression of InitClosure.fnGlobal :
/// (Swift.Int)`, a type the variable does not have.

private let initializerClosure =
    "closure #1 (Swift.Int) -> Swift.Int in variable initialization expression of M.fnGlobal : (Swift.Int) -> Swift.Int"

@Test func aStorageOwnersNameEndsBeforeItsType() {
    let owner = DisassembledFunction.foreignClosureOwner(of: initializerClosure, caller: "M.callFn(Swift.Int) -> Swift.Int")
    #expect(owner == "variable initialization expression of M.fnGlobal")
    #expect(DisassembledFunction.strippedCallee(initializerClosure, closureOwner: owner)
        == "closure #1 in variable initialization expression of M.fnGlobal")
    // An accessor of a property of function type, as before.
    #expect(DisassembledFunction.foreignClosureOwner(
        of: "closure #1 (Swift.Int) -> Swift.Int in M.C.h.getter : (Swift.Int) -> Swift.Int",
        caller: "M.callFn(Swift.Int) -> Swift.Int") == "M.C.h.getter")
}

@Test func aFunctionOwnersNameStillEndsAtItsArrow() {
    #expect(DisassembledFunction.foreignClosureOwner(
        of: "closure #1 (Swift.Int) -> Swift.Int in M.make(Swift.Int) -> (Swift.Int) -> Swift.Int",
        caller: "M.callFn(Swift.Int) -> Swift.Int") == "M.make(Swift.Int)")
    // A colon after the signature's arrow is a conformance's, not storage's.
    #expect(DisassembledFunction.foreignClosureOwner(
        of: "closure #1 (Swift.Int) -> Swift.Int in protocol witness for M.P.run(Swift.Int) -> Swift.Int in conformance M.S : M.P in M",
        caller: "M.callFn(Swift.Int) -> Swift.Int") == "protocol witness for M.P.run(Swift.Int)")
}

@Test func aClosureInAGlobalsInitializerIsNamedWithoutACutTypeIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libInitClosure.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        let function = try #require(functions.first { $0.demangledName?.hasPrefix("InitClosure.callFn(") == true })
        for text in [function.renderStructured(), function.renderPseudo()] {
            #expect(!text.contains("fnGlobal : (Swift.Int)("), Comment(rawValue: text))
            // Only -Onone keeps the call; -O and -Osize inline the closure.
            if level == "Onone" {
                #expect(
                    text.contains("return closure #1 in variable initialization expression of InitClosure.fnGlobal(arg0)"),
                    Comment(rawValue: text))
            }
        }
    }
}
