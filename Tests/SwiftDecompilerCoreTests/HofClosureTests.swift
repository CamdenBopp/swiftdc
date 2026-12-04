import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A closure passed straight to `reduce` or `map` is emitted at -Onone at
/// that function's abstraction: it writes its Int through x8 and leaves
/// nothing in x0, and its partial-apply forwarder hands the caller's x8 on
/// (hofclosure.swift). The forwarder rendered `return closure #1 (arg0,
/// arg1, context[0x10])`, a value the closure never returns.
@Test func aForwarderOfAnX8ClosureClaimsNoResultIfPresent() async throws {
    let path = "Fixtures/Sample/libHofClosure.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func forwarder(_ enclosing: String) throws -> String {
        try #require(functions.first {
            $0.displayName.hasPrefix("partial apply forwarder for closure #1 ")
                && $0.displayName.contains(" in HofClosure.\(enclosing)(")
        }, "\(enclosing)").renderStructured()
    }
    for enclosing in ["sumWith", "firstDoubled"] {
        let text = try forwarder(enclosing)
        #expect(text.contains("closure #1 ("), Comment(rawValue: text))
        #expect(!text.contains("return closure #1"), Comment(rawValue: text))
    }
}

/// A call to a closure is believed to return in x0 only on its body's
/// word that it never reads x8: its printed type cannot say.
@Test func aLocalFunctionCallNeedsItsBodysConvention() {
    let closure = "closure #1 (Swift.Int) -> Swift.Int in M.f(Swift.Int) -> Swift.Int"
    #expect(ValueTracer.leavesNoRegisterResult(callee: closure, convention: nil))
    #expect(!ValueTracer.leavesNoRegisterResult(callee: closure, convention: .direct))
    #expect(ValueTracer.leavesNoRegisterResult(callee: "M.g(Swift.Int) -> Swift.Int", convention: .indirect(sizeBytes: 8)))
    #expect(!ValueTracer.leavesNoRegisterResult(callee: "M.g(Swift.Int) -> Swift.Int", convention: nil))
    // A declared one-register result is the convention of an ordinary
    // callee; a body's x8 read does not override it. A closure's does.
    #expect(!ValueTracer.leavesNoRegisterResult(callee: "M.g(Swift.Int) -> Swift.Int", convention: .indirect(sizeBytes: 8), declaresOneRegister: true))
    #expect(ValueTracer.leavesNoRegisterResult(callee: closure, convention: .indirect(sizeBytes: 8), declaresOneRegister: true))
}

/// A closure's result is its own type, before its ` in <context>`, not
/// the enclosing function's last arrow: `countAbove`'s closure returns a
/// Bool in w0 though `countAbove` returns an Int, and both it and its
/// forwarder declined their result (hofclosure.swift).
@Test func aClosureReturnsItsOwnResultTypeIfPresent() async throws {
    let path = "Fixtures/Sample/libHofClosure.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let forwarder = try #require(functions.first {
        $0.displayName.hasPrefix("partial apply forwarder for closure #1 ") && $0.displayName.contains(" in HofClosure.countAbove(")
    }).renderStructured()
    // The forwarder masks the Bool it hands on (`and w0, w0, #1`).
    #expect(forwarder.contains("return (closure #1 (arg0, context[0x10]) & 1)"), Comment(rawValue: forwarder))
}

@Test func aClosureResultTypeIsReadBeforeItsContext() {
    #expect(Disassembler.swiftReturnTypeName(
        forDemangledName: "closure #1 (Swift.Int) -> Swift.Bool in M.count(Swift.Int) -> Swift.Int") == "Swift.Bool")
    #expect(Disassembler.swiftReturnTypeName(
        forDemangledName: "closure #1 (Swift.Int) -> Swift.Int in M.f(Swift.Int) -> ()") == "Swift.Int")
    #expect(Disassembler.swiftReturnTypeName(
        forDemangledName: "closure #1 (Swift.Int) -> () in M.f(Swift.Int) -> Swift.Int") == nil)
    #expect(Disassembler.swiftReturnTypeName(
        forDemangledName: "closure #1 () -> (Swift.Int) -> Swift.Int in M.f() -> Swift.Int") == nil)
    #expect(Disassembler.swiftReturnTypeName(forDemangledName:
        "partial apply forwarder for closure #1 (Swift.Int) -> Swift.Bool in M.count(Swift.Int) -> Swift.Int") == "Swift.Bool")
}
