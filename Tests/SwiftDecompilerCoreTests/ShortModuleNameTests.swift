import Foundation
import Testing
@testable import SwiftDecompilerCore

/// shortmodule.swift built as modules M, P3 and A. A module name that is
/// one capital letter prints like a generic parameter, and a result of
/// type `M.Pair` was taken for one register: `makePair(x, 1).a + 5` read
/// `return (M.makePair(arg0, 1) + 5)`, the same text as a read of `.b`.
@Test(arguments: ["M", "P3", "A"])
func aResultOfAShortModulesTypeIsNotOneRegisterIfPresent(module: String) async throws {
    let path = "Fixtures/Sample/libShortModule.\(module).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func body(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName.hasPrefix("\(module).\(name)(") }, "\(name)")
        return function.renderStructured().components(separatedBy: "\n").dropFirst()
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "}" }
    }
    // Two registers: the call is a statement, and the field read is unknown.
    #expect(try body("pairFirst") == ["\(module).makePair(arg0, 1)", "return (? + 5)"])
    #expect(try body("diSecond") == ["\(module).makeDI(arg0, 1.5)", "return (? + 5)"])
    #expect(try body("diFirst") == ["\(module).makeDI(arg0, 1.5)", "return ?"])
    #expect(try body("branchOnPairFirst") == ["\(module).makePair(arg0, 1)", "return ((? > 3) ? 11 : 22)"])
    // An enum with payloads.
    #expect(try body("choiceFirst") == ["\(module).makeChoice(arg0)", "return (? + 5)"])
    // One field: x0 is that field.
    #expect(try body("wrapOnly") == ["return (\(module).makeWrap(arg0).a + 5)"])
}

@Test func aModuleNameIsToldFromAParameter() {
    #expect(Disassembler.isNominalResult("M.Pair", of: "M.makePair(Swift.Int, Swift.Int) -> M.Pair"))
    #expect(Disassembler.isNominalResult("P3.Pair", of: "P3.makePair(Swift.Int, Swift.Int) -> P3.Pair"))
    // The callee declares a parameter with the module's name: both readings.
    #expect(!Disassembler.isNominalResult("A.Pair", of: "A.proj<A where A: A.HasPair>(A) -> A.Pair"))
    #expect(!Disassembler.isNominalResult("A.Pair", of: "A.Box<A>.first() -> A.Pair"))
    // The result is a parameter, or holds one.
    #expect(!Disassembler.isNominalResult("A", of: "M.copy<A>(A) -> A"))
    #expect(!Disassembler.isNominalResult("M.Box<A>", of: "M.box<A>(A) -> M.Box<A>"))
    // Another short module's type is not this callee's module.
    #expect(!Disassembler.isNominalResult("Q.Pair", of: "M.other() -> Q.Pair"))
}
