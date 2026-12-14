import Testing
import Foundation
@testable import SwiftDecompilerCore

/// An arm64e selector stub ends `adrp x17; add x17, x17, #slot; ldr x16,
/// [x17]; braa x16, x17`. It was not recognised, so every stub send in
/// an arm64e image read `sub_<stub>(recovered_args: …)` and `xrefs
/// --selector` listed none (Terminal.app, `count`: 0 sends).
/// libSelXrefs.arm64e is selxrefs.m and its siblings built for arm64e,
/// with selxrefsauth.s's three stubs that open the same way and do not
/// send.
@Test func anAuthenticatedSelectorStubIsNamedIfPresent() async throws {
    let path = "Fixtures/Sample/libSelXrefs.arm64e.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    // Only the linker's two stubs: not the one whose slot is puts', the
    // one whose x17 is not the slot's address, or the one that jumps
    // through x17.
    #expect(Disassembler().objcStubNames(in: machO).values.sorted() == ["objc_msgSend$ping:", "objc_msgSend$pong"])
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func body(_ name: String) throws -> [String] {
        try #require(functions.first { $0.displayName == name }, "\(functions.map(\.displayName))").renderStructured()
            .components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    #expect(try body("_viaStub").contains("let r0 = [arg0 ping:1]"))
    #expect(try body("_other").contains("let r0 = [arg0 pong]"))
    for caller in ["_callsPutsSlotStub", "_callsOtherDiscriminatorStub", "_callsSwappedStub"] {
        let lines = try body(caller)
        #expect(lines.contains { $0.hasPrefix("sub_") }, "\(lines)")
        #expect(!lines.contains { $0.contains("ping:") }, "\(lines)")
    }
}

/// The selector query sees the arm64e stub send.
@Test func anAuthenticatedStubSendIsListedIfPresent() async throws {
    let path = "Fixtures/Sample/libSelXrefs.arm64e.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    let disassembler = Disassembler()
    let index = SelectorCrossReferences.index(in: machO, disassembler: disassembler)
    let functions = await withStableDependencies {
        await disassembler.disassembleStreaming(machO: machO) {
            SelectorCrossReferences.references(of: $0, index: index, selectors: ["ping:"])
        }
    }
    let sends = functions.flatMap { function in function.sites.filter { $0.kind != .load }.map { "\(function.name) \($0.kind)" } }
    #expect(sends == ["_viaStub stubSend", "_viaSelref selrefSend", "_tailSelref selrefSend", "-[SY ping:] superSend"])
}
