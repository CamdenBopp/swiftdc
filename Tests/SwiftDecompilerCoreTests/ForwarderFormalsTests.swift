import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A call to a partial-apply forwarder takes its closure's formals only:
/// captures and generic bindings come from the context in x20. Its name
/// ends with the enclosing function's signature, which laid the call out,
/// so `make<T: P>(t)()` at -Osize read `forwarder(make(arg0))`, a stale x0
/// the forwarder overwrites unread (forwarderformals.swift; found by the
/// sprint #187 agent). A closure with a formal still takes it.
@Test func aForwarderOfAClosureWithNoFormalsTakesNoArgumentIfPresent() async throws {
    let path = "Fixtures/Sample/libForwarderFormals.Osize.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func render(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix("ForwarderFormals.\(name)<") }, Comment(rawValue: name))
            .renderStructured()
    }
    let callIt = try render("callIt")
    #expect(callIt.contains("closure #1 in ForwarderFormals.make<A where A: ForwarderFormals.P>(A)()\n"), "\(callIt)")
    #expect(!callIt.contains("(ForwarderFormals.make<"), "\(callIt)")
    let callAdd = try render("callAdd")
    #expect(callAdd.contains("closure #1 in ForwarderFormals.makeAdd<A where A: ForwarderFormals.P>(A)(5)\n"), "\(callAdd)")
}

@Test func theForwardedNameDropsEitherPrefix() {
    #expect(Disassembler.forwardedFunctionName("partial apply forwarder for closure #1 () -> Swift.Int in M.f() -> () -> Swift.Int")
        == "closure #1 () -> Swift.Int in M.f() -> () -> Swift.Int")
    #expect(Disassembler.forwardedFunctionName("merged partial apply forwarder for closure #2 () in M.g()") == "closure #2 () in M.g()")
    #expect(Disassembler.forwardedFunctionName("M.h() -> ()") == "M.h() -> ()")
}
