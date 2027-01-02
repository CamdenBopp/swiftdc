import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A suspension that tail-calls the concurrency runtime had no declared
/// arity, so its list was the registers the tracer still held, trimmed of
/// unknowns. `add x0, x22, #0x10; b swift_continuation_await` read
/// `swift_continuation_await()`, and `add x0, x22, #0x10; add x1, x22,
/// #0x2b8; add x3, x22, #0x290; b swift_asyncLet_finish`, with the resume
/// function in x2 set on two paths, read `await swift_asyncLet_finish()`:
/// calls that take nothing, for entries that take one and four.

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

private let concurrencyRuntime = "/usr/lib/swift/libswift_Concurrency.dylib"

@Test func aRuntimeSuspensionTakesItsDeclaredRegisters() {
    // swift/include/swift/Runtime/Concurrency.h:1100-1101 and :506-510.
    #expect(DisassembledFunction.knownCArity(of: "swift_continuation_await") == 1)
    #expect(DisassembledFunction.knownCArity(of: "swift_asyncLet_finish") == 4)
    // The caller's context goes in x22, which is not an argument register.
    #expect(ValueTracer.CallFacts(callee: "swift_asyncLet_finish", namedABIContract: true).passedRegisters
        == [.x(0), .x(1), .x(2), .x(3)])
    #expect(ValueTracer.CallFacts(callee: "swift_continuation_await", namedABIContract: true).passedRegisters
        == [.x(0)])
}

@Test func aRuntimeSuspensionsArityIsTheRuntimesOwn() {
    for name in ["swift_continuation_await", "swift_asyncLet_finish"] {
        // A function that only shares the spelling gets no count.
        #expect(DisassembledFunction.knownCArity(of: name, namedABIContract: false) == nil, "\(name)")
        #expect(NonThrowingABIProviders.permits(name, from: concurrencyRuntime), "\(name)")
        #expect(NonThrowingABIProviders.permits(name, from: "@rpath/libswift_Concurrency.dylib"), "\(name)")
        #expect(!NonThrowingABIProviders.permits(name, from: "/usr/lib/swift/libswiftCore.dylib"), "\(name)")
        // The count says nothing about the error register: a throwing
        // continuation resumes with its error.
        #expect(!ValueTracer.hasKnownNonThrowingABIName(name), "\(name)")
    }
}

@Test func aRuntimeSuspensionShowsEveryDeclaredArgumentIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libSuspendWords.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        for flat in [false, true] {
            let text = functions.map { flat ? $0.renderPseudo() : $0.renderStructured() }.joined(separator: "\n")
            // `checked` and `unsafeThrowing`, or at -Onone the two
            // `with…Continuation` bodies emitted into this image.
            let awaits = argumentLists(of: "swift_continuation_await", in: text)
            #expect(awaits.count == 2, "\(level)\n\(text)")
            for call in awaits {
                #expect(call.count == 1 && call != ["…"], "\(level) \(call)")
            }
            // One finish at -O and -Osize, one on each path at -Onone.
            let finishes = argumentLists(of: "swift_asyncLet_finish", in: text)
            #expect(finishes.count == (level == "Onone" ? 2 : 1), "\(level)\n\(text)")
            for call in finishes {
                #expect(call.count == 4 && !call.contains("…"), "\(level) \(call)")
                // `add x0, x22, #…; add x1, x22, #…`: addresses in the
                // function's own context, which have no name.
                #expect(Array(call.prefix(2)) == ["?", "?"], "\(level) \(call)")
            }
            if level == "Onone" {
                // Each path's resume function is one value there.
                #expect(finishes.allSatisfy { $0.dropFirst(2).first?.contains("suspend resume partial function for SuspendWords.throwingLet(") == true },
                        "\(finishes)")
            }
        }
    }
}
