import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint O02-a. `bl producer; b swift_retain` is one call to the producer:
/// the retain returns its argument. The tail printed
/// `return swift_retain(producer(…))` and the producer was also printed as
/// a statement of its own above it, so one `bl` read as two calls, and
/// `Holder.get`, which adds to a global, as running twice.
/// tailretain.swift states each body's true behaviour.
private func rendered(_ prefix: String) async throws -> [String]? {
    let path = "Fixtures/Sample/libTailRetain.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    let function = try #require(functions.first { $0.displayName.hasPrefix(prefix) },
                                "\(prefix) is not among \(functions.map(\.displayName))")
    return [function.renderStructured(), function.renderPseudo()]
}

private func occurrences(of needle: String, in text: String) -> Int {
    text.components(separatedBy: needle).count - 1
}

@Test(arguments: ["TailRetain.current()", "TailRetain.pick(", "TailRetain.borrowed(",
                  "TailRetain.Holder.get()", "TailRetain.noted("])
func aProducerRetainedInTheTailIsPrintedOnceIfPresent(prefix: String) async throws {
    guard let views = try await rendered(prefix) else { return }
    let producer = "function signature specialization <Return = Owned To Guaranteed> of "
    for text in views {
        #expect(text.contains("    return swift_retain(\(producer)"), Comment(rawValue: text))
        #expect(occurrences(of: producer, in: text) == 1, Comment(rawValue: text))
    }
}

/// Controls. A plain tail call is one call, a result used before it is
/// returned is still bound once, and a call ahead of the producer in the
/// specialized body is still its own statement.
@Test func aPlainTailCallIsStillOneCallIfPresent() async throws {
    guard let views = try await rendered("TailRetain.forward()") else { return }
    for text in views {
        #expect(text.contains("    return TailRetain.make()\n"), Comment(rawValue: text))
        #expect(occurrences(of: "TailRetain.make()", in: text) == 1, Comment(rawValue: text))
    }
}

@Test func aResultUsedBeforeItIsReturnedIsStillBoundIfPresent() async throws {
    guard let views = try await rendered("TailRetain.stamped()") else { return }
    for text in views {
        #expect(text.contains("    let r0 = TailRetain.make()\n"), Comment(rawValue: text))
        #expect(text.contains("    return r0\n"), Comment(rawValue: text))
    }
}

@Test func aCallAheadOfTheProducerKeepsItsStatementIfPresent() async throws {
    guard let views = try await rendered(
        "function signature specialization <Return = Owned To Guaranteed> of TailRetain.noted(") else { return }
    for text in views { #expect(text.contains("    TailRetain.note()\n"), Comment(rawValue: text)) }
}
