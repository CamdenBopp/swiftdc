import Foundation
import Testing
@testable import SwiftDecompilerCore

/// `swift_asyncLet_get` and `swift_asyncLet_get_throwing` take the async
/// let, its result buffer, the resume function and a child context in x0 to
/// x3, and the caller's context in x22 (swift/include/swift/Runtime/
/// Concurrency.h:431-435 and :465-470). With no declared arity the list was
/// trimmed of its unknown tail: `await swift_asyncLet_get_throwing(?, ?, (2)
/// suspend resume partial function for …)`, three for a call that takes four.

/// The argument lists of every call to `callee` in `text`, each split at its
/// top-level commas: `[[]]` for one call that takes nothing.
private func argumentLists(of callee: String, in text: String) -> [[String]] {
    var lists: [[String]] = []
    var searchStart = text.startIndex
    while let found = text.range(of: callee + "(", range: searchStart..<text.endIndex) {
        searchStart = found.upperBound
        if found.lowerBound > text.startIndex {
            let before = text[text.index(before: found.lowerBound)]
            if before.isLetter || before.isNumber || before == "_" { continue }
        }
        var depth = 1
        var index = found.upperBound
        while index < text.endIndex, depth > 0 {
            if text[index] == "(" { depth += 1 } else if text[index] == ")" { depth -= 1 }
            if depth > 0 { index = text.index(after: index) }
        }
        let inner = text[found.upperBound..<index]
        lists.append(inner.isEmpty ? [] : DisassembledFunction.splitTopLevelArguments(inner))
    }
    return lists
}

@Test func anAsyncLetGetTakesItsDeclaredRegisters() {
    for name in ["swift_asyncLet_get", "swift_asyncLet_get_throwing"] {
        #expect(DisassembledFunction.knownCArity(of: name) == 4, "\(name)")
        #expect(DisassembledFunction.knownCArity(of: name, namedABIContract: false) == nil, "\(name)")
        #expect(NonThrowingABIProviders.permits(name, from: "/usr/lib/swift/libswift_Concurrency.dylib"), "\(name)")
        // The throwing get resumes with its error: no error-register claim.
        #expect(!ValueTracer.hasKnownNonThrowingABIName(name), "\(name)")
    }
}

@Test func aThrowingAsyncLetGetShowsItsChildContextIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libSuspendWords.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        for flat in [false, true] {
            let text = functions.map { flat ? $0.renderPseudo() : $0.renderStructured() }.joined(separator: "\n")
            let gets = argumentLists(of: "swift_asyncLet_get_throwing", in: text)
            #expect(gets.count == 1, "\(level)\n\(text)")
            for call in gets {
                #expect(call.count == 4 && !call.contains("…"), "\(level) \(call)")
                #expect(call.dropFirst(2).first?.hasPrefix("(2) suspend resume partial function for SuspendWords.throwingLet(") == true,
                        "\(level) \(call)")
            }
        }
    }
}

@Test(arguments: ["Fixtures/Sample/libAwaitResults.onone.dylib", "Fixtures/Sample/libAwaitResults.opt.dylib"])
func anAsyncLetGetShowsItsChildContextIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    for flat in [false, true] {
        let text = functions.map { flat ? $0.renderPseudo() : $0.renderStructured() }.joined(separator: "\n")
        let gets = argumentLists(of: "swift_asyncLet_get", in: text)
        #expect(gets.count == 2, Comment(rawValue: text))
        for call in gets {
            #expect(call.count == 4 && !call.contains("…"), "\(call)")
        }
    }
}
