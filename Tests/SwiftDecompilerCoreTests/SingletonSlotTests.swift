import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L02-a. A one-case enum takes no register, and a call's layout
/// left it unplaced, which unplaces everything after it: `take(a, .only,
/// b)` read `take(arg0, ?, ?)` with `b` sitting in x1. It keeps its place
/// in the list now and the parameters after it keep their registers.
/// singletonslot.swift states the true behaviour.
private func call(_ caller: String, in image: String) async throws -> [String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    let function = try #require(functions.first { $0.displayName.hasPrefix("SingletonSlot.\(caller)(") })
    return [function.renderStructured(), function.renderPseudo()]
}

@Test(arguments: ["libSingletonSlot.dylib", "libSingletonSlot.size.dylib"])
func aParameterAfterAOneCaseEnumKeepsItsRegisterIfPresent(image: String) async throws {
    for (caller, expected) in [("callTake", "SingletonSlot.take(arg0, ?, arg1)"),
                               ("callMix", "SingletonSlot.mix(arg0, ?, arg1)"),
                               ("callTail", "SingletonSlot.tail(arg0, arg1, ?)")] {
        guard let views = try await call(caller, in: image) else { return }
        for text in views { #expect(text.contains(expected), Comment(rawValue: "\(image) \(caller)\n\(text)")) }
    }
}

/// Built with library evolution the enum is resilient and passed by
/// address: `b` is in x2, and nothing after the enum is placed.
@Test func aResilientOneCaseEnumStillTakesARegisterIfPresent() async throws {
    guard let views = try await call("callTake", in: "libSingletonSlot.resilient.dylib") else { return }
    for text in views {
        #expect(text.contains("SingletonSlot.take(arg0, ?, ?)"), Comment(rawValue: text))
        #expect(!text.contains("SingletonSlot.take(arg0, ?, arg1)"), Comment(rawValue: text))
    }
}

/// An Optional of one has a case of its own to carry. It is not placed,
/// and nothing after it is.
@Test func anOptionalOfAOneCaseEnumIsNotZeroSizedIfPresent() async throws {
    guard let views = try await call("callOptional", in: "libSingletonSlot.dylib") else { return }
    for text in views { #expect(text.contains("SingletonSlot.viaOptional(arg0, ?, ?)"), Comment(rawValue: text)) }
}
