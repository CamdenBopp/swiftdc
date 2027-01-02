import Foundation
import Testing
@testable import SwiftDecompilerCore

/// `throw makeFault(n)` is one `bl makeFault; mov x21, x0; bl
/// swift_willThrow; …; ret`. The hook and the exit read the same single
/// result, and the exit did not count as a use: the call was spelled at
/// both, `swift_willThrow(ThrowSites.makeFault(arg0))` then `throw
/// ThrowSites.makeFault(arg0)`, which reads as two calls.

private func occurrences(of needle: String, in text: String) -> Int {
    text.components(separatedBy: needle).count - 1
}

@Test func aThrownCallResultIsSpelledOnceIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libThrowSites.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("ThrowSites.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // One `bl makeFault`, one spelling, at every level.
            let made = try body("throwMade(", flat: flat)
            let comment = Comment(rawValue: "\(level)\n\(made)")
            #expect(occurrences(of: "ThrowSites.makeFault(arg0)", in: made) == 1, comment)
            // At -Osize the hook is in an outlined tail and the exit is
            // unresolved: there was one spelling already.
            if level != "Osize" {
                #expect(made.contains("let r0 = ThrowSites.makeFault(arg0)"), comment)
                #expect(made.contains("swift_willThrow(r0)"), comment)
                #expect(made.contains("throw r0"), comment)

                // A fresh box is no source value: its exit prints `throw
                // ?`, reads nothing, and binds nothing.
                let blank = try body("throwBlank(", flat: flat)
                #expect(blank.contains("swift_willThrow(swift_allocError("), Comment(rawValue: "\(level)\n\(blank)"))
                #expect(blank.contains("throw ?"), Comment(rawValue: "\(level)\n\(blank)"))
            }
        }
    }
}
