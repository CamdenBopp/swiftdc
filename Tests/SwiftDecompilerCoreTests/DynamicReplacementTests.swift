import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A `dynamic` member's entry asks `swift_getFunctionReplacement` for the
/// installed implementation and branches to it with the caller's registers.
/// Its original body ignoring `self` proved nothing: `callerHolder` rendered
/// `return DynRepl.Holder.value()`, while with a replacement that reads
/// `self.x` installed the call returns 40 for `Holder(4)` (sprint #170,
/// `dynamicreplace.swift`). -O inlines the thunk and declines its call.
@Test func aReplaceableMembersCallKeepsItsReceiverIfPresent() async throws {
    for level in ["Onone", "Osize"] {
        let path = "Fixtures/Sample/libDynamicReplace.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else { return }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func render(_ name: String) throws -> String {
            try #require(functions.first { $0.displayName.hasPrefix("DynRepl.\(name)(") }, "\(name) \(level)")
                .renderStructured()
        }
        for (caller, call) in [("callerHolder", "DynRepl.Holder.value(self: arg0)"),
                               ("callerS", "DynRepl.S.touch(self: arg0)"),
                               ("callerK", "DynRepl.K.prop.getter(self: arg0)")] {
            let text = try render(caller)
            #expect(text.contains("return \(call)"), "\(level) \(caller): \(text)")
        }
    }
    // The exact body of a member that is not `dynamic` is what runs, so a
    // receiver it never reads is not placed, and is printed unknown (-Onone: -O and -Osize fold
    // `Plain.value` away).
    let path = "Fixtures/Sample/libDynamicReplace.Onone.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let plain = try #require(functions.first { $0.displayName.hasPrefix("DynRepl.callerPlain(") }).renderStructured()
    #expect(plain.contains("return DynRepl.Plain.value(self: ?)"), "\(plain)")
}
