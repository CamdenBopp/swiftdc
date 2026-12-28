import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A C function with no signature and no caller rendered a bare `return`,
/// which reads as void: `long konst(void) { return 42; }` said nothing of
/// its 42. Whether x0 is a result is not in the binary, so it is shown as
/// a comment on the return (`unprovenresult.c`, -O2). Left out: an x0 still
/// holding the first argument (every void function would show it), one
/// that is only the last call's result (every function ending in a call
/// leaves one), and any
/// function whose callers or body are evidence about its result.
@Test func aSignaturelessReturnShowsWhatX0HoldsIfPresent() async throws {
    let path = "Fixtures/Sample/libUnprovenResult.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func structured(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName == name }, "no \(name)").renderStructured()
    }
    let konst = try structured("_konst")
    #expect(konst.contains("return // x0 = 42"), Comment(rawValue: konst))
    let scaled = try structured("_scaled")
    #expect(scaled.contains("return // x0 = "), Comment(rawValue: scaled))
    #expect(scaled.contains("arg0") && scaled.contains("arg1"), Comment(rawValue: scaled))
    // Built from a call's result: the call is bound where it is made and
    // the comment names the binding, so the call is spelled once.
    let two = try structured("_twoArgs")
    #expect(two.contains("let r0 = use(") && two.contains("return // x0 = (r0 + arg1)"), Comment(rawValue: two))
    #expect(two.components(separatedBy: "use(").count == 2, Comment(rawValue: two))
    // A call that cannot be bound (hidden runtime bookkeeping) is not
    // spelled in a comment alone.
    let hidden = try structured("_hidden")
    // x0 was written after it, which is noted without the call.
    #expect(hidden.contains("return // x0 = ?") && !hidden.contains("// x0 = swift"), Comment(rawValue: hidden))
    // The last call's result alone is no evidence of a result, and none
    // is claimed: x0 is whatever `use` or `other` left, which may be a
    // value, so the return says it is not known. The call is not bound.
    let either = try structured("_eitherCall")
    #expect(either.contains("return // x0 = ?") && !either.contains("let r"), Comment(rawValue: either))
    let last = try structured("_lastCall")
    #expect(last.contains("return // x0 = ?") && !last.contains("let r"), Comment(rawValue: last))
    let quiet = try structured("_quiet")
    #expect(!quiet.contains("// x0"), Comment(rawValue: quiet))

    // A Swift symbol is outside the rule: its mangling names what it is.
    // A metadata accessor's runtime contract returns the metadata in x0,
    // so it says what x0 holds (`isTypeMetadataAccessor`).
    let swift = "Fixtures/Sample/libMixedSelf.dylib"
    guard FileManager.default.fileExists(atPath: swift) else { return }
    let swiftFunctions = try await withStableDependencies { try await Disassembler().disassemble(path: swift) }
    for function in swiftFunctions where function.displayName.hasPrefix("type metadata accessor") {
        #expect(function.renderStructured().contains("return // x0 = type metadata for MixedSelf."), Comment(rawValue: function.renderStructured()))
    }
}
