import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint C01-b. A returned function value is its code in x0 and its
/// context in x1. The result had no bank, so the code word alone stood for
/// the call, the context was nothing, and a call through the pair read
/// `make(arg0)` then `indirect_call(?, …)`. thickresult.swift and
/// thickresult.s state the true behaviour.
private let unoptimized = "libThickResult.dylib"
private let images = [unoptimized, "libThickResult.opt.dylib", "libThickResult.size.dylib"]

private func function(_ name: String, in image: String) async throws -> DisassembledFunction? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    return try #require(functions.first { $0.symbol == name || $0.displayName.hasPrefix("ThickResult.\(name)(") },
                        "\(name) in \(image)")
}

private func views(_ name: String, in image: String) async throws -> [String]? {
    guard let function = try await function(name, in: image) else { return nil }
    return [function.renderStructured(), function.renderPseudo()]
}

/// The authored pairing is the same at every level; the compiled callers
/// keep the call only unoptimized.
@Test(arguments: images)
func aCallThroughAReturnedFunctionValueNamesItsProducerIfPresent(image: String) async throws {
    guard let function = try await function("_thick_result_paired", in: image) else { return }
    for view in [function.renderStructured(), function.renderPseudo()] {
        #expect(view.contains("ThickResult.make(arg0)(recovered_args: [arg1, …])"), Comment(rawValue: "\(image)\n\(view)"))
        #expect(view.components(separatedBy: "ThickResult.make(").count == 2, Comment(rawValue: "\(image)\n\(view)"))
        #expect(!view.contains("indirect_call"), Comment(rawValue: "\(image)\n\(view)"))
    }
    let call = try #require(function.instructions.first { $0.functionValueTarget != nil })
    #expect(call.functionValueTarget == "ThickResult.make(arg0)")
    #expect(call.annotation?.contains("through=ThickResult.make(arg0)") == true)
}

@Test func compiledCallersCallThroughTheirOwnFunctionValueIfPresent() async throws {
    let expected: [(String, [String])] = [
        ("once", ["ThickResult.make(arg0)(recovered_args: [arg1, …])"]),
        ("twice", ["let r0 = ThickResult.make(arg0)", "r0(recovered_args: [arg1, …])", "r0(recovered_args: [arg2, …])"]),
        ("mixed", ["let r0 = ThickResult.make(arg0)", "let r1 = ThickResult.other(arg0)",
                   "r0(recovered_args: [arg1, …])", "r1(recovered_args: [arg1, …])"]),
        ("handOn", ["let r0 = ThickResult.make(arg0)", "ThickResult.apply(r0, arg1)"]),
    ]
    for (caller, lines) in expected {
        guard let views = try await views(caller, in: unoptimized) else { return }
        for view in views {
            for line in lines { #expect(view.contains(line), Comment(rawValue: "\(caller)\n\(view)")) }
            #expect(!view.contains("indirect_call"), Comment(rawValue: "\(caller)\n\(view)"))
        }
    }
}

/// Code from one call with another's context, code with no context, and a
/// C function pointer, which has none: no function value is named.
@Test(arguments: images)
func aCodeWordWithoutItsOwnContextIsNoFunctionValueIfPresent(image: String) async throws {
    for (caller, producers) in [("_thick_result_crossed", ["ThickResult.make(arg0)\n", "ThickResult.other(arg0)\n"]),
                                ("_thick_result_code_only", ["ThickResult.make(arg0)\n"]),
                                ("_thick_result_words", ["ThickResult.words(arg0)\n"]),
                                ("_thick_result_buffered", ["ThickResult.make(arg0)\n"])] {
        guard let function = try await function(caller, in: image) else { return }
        #expect(function.instructions.allSatisfy { $0.functionValueTarget == nil })
        for view in [function.renderStructured(), function.renderPseudo()] {
            for producer in producers { #expect(view.contains(producer), Comment(rawValue: "\(image) \(caller)\n\(view)")) }
            #expect(view.contains("indirect_call(?, recovered_args: [arg1, …])"), Comment(rawValue: "\(image) \(caller)\n\(view)"))
        }
    }
    guard image == unoptimized, let views = try await views("onceC", in: image) else { return }
    for view in views {
        #expect(view.contains("ThickResult.makeC()\n"), Comment(rawValue: view))
        #expect(view.contains("indirect_call(?, recovered_args: [arg0, …])"), Comment(rawValue: view))
    }
}

/// The bank itself: a thick function result is two words; a C function
/// pointer's is not decided here.
@Test func aFunctionTypedResultIsNotOneRegister() {
    func bank(_ callee: String) -> ValueTracer.CallResultBank {
        Disassembler.callResultBank(of: callee, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex())
    }
    #expect(bank("ThickResult.make(Swift.Int) -> (Swift.Int) -> Swift.Int") == .notOneRegister)
    #expect(bank("ThickResult.makeC() -> @convention(c) (Swift.Int) -> Swift.Int") == .unknown)
    #expect(bank("ThickResult.apply((Swift.Int) -> Swift.Int, Swift.Int) -> Swift.Int") == .integer)
}

/// The note is not a callee's name where a name is read from the text.
@Test func aFunctionValueNoteIsNotACalleeName() {
    let call = Instruction(address: 0x10, text: "blr\tx8",
                           annotation: "through=ThickResult.make(arg0)  args(arg1)", controlFlow: .call)
    #expect(DisassembledFunction.calleeName(of: call) == nil)
}
