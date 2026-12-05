import Foundation
import Testing
@testable import SwiftDecompilerCore

/// objcpairforward.m states each body's behaviour.
private let images = ["libObjCPairForward.O0.dylib", "libObjCPairForward.O1.dylib", "libObjCPairForward.Os.dylib"]

private func bodies(in image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "[FW")
    }
    return Dictionary(functions.map { ($0.displayName, [$0.renderStructured(), $0.renderPseudo()]) },
                      uniquingKeysWith: { first, _ in first })
}

private func count(_ needle: String, in text: String) -> Int { text.components(separatedBy: needle).count - 1 }

/// A two-word send followed by a selector-stub send was not printed at
/// all: `[self pairFrom:x]; return [self oneFrom:x];` read `return [self
/// oneFrom:arg0]` at -O1 and -Os. The second member the first send left
/// in x1 sat in the second send's `_cmd` slot, which a stub loads itself,
/// and counted as a use of the first send.
@Test(arguments: images)
func aSendBeforeASelectorStubSendIsPrintedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let expected = [
        "-[FWBox dropThenOne:]": ["[self pairFrom:arg0]", "return [self oneFrom:arg0]"],
        "-[FWBox mixed:]": ["[self pairFrom:arg0]", "[self pairFrom:(arg0 + 1)]"],
        "-[FWBox localSend:]": ["[self pairFrom:arg0]", "[self take:"],
        "-[FWBox passOn:]": ["[self pairFrom:arg0]", "[self takePair:"],
    ]
    for (name, lines) in expected {
        for body in try #require(bodies[name], "\(name)") {
            for line in lines { #expect(count(line, in: body) == 1, "\(image) \(name):\n\(body)") }
        }
    }
}

/// A send whose result is an argument stays nested and prints once: the
/// second argument of a C call, and the argument of a stub send.
@Test(arguments: images)
func aSendPassedAsAnArgumentStaysNestedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    for body in try #require(bodies["-[FWBox nestedInCall:]"]) {
        #expect(body.contains("return fwTwo(arg0, [self oneFrom:arg0])"), "\(image):\n\(body)")
        #expect(count("oneFrom:", in: body) == 1, "\(image):\n\(body)")
    }
    for body in try #require(bodies["-[FWBox twice:]"]) {
        #expect(body.contains("return [self oneFrom:[self oneFrom:arg0]]"), "\(image):\n\(body)")
        #expect(count("oneFrom:", in: body) == 2, "\(image):\n\(body)")
    }
}
