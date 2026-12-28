import Foundation
import Testing
@testable import SwiftDecompilerCore

/// The stable command-line surface (docs/CLI-SURFACE.md, M4 of
/// docs/STABLE-1.0.md) against the built binary. The document is the
/// promise: an option it lists and the binary lacks was removed, and one
/// the binary has and it does not list was added without being written
/// down. Either fails here.

private let cliBinary = URL(fileURLWithPath: ".build/debug/swiftdc")

private func cli(_ arguments: [String]) throws -> (status: Int32, out: String, err: String) {
    let process = Process(), out = Pipe(), err = Pipe()
    process.executableURL = cliBinary
    process.arguments = arguments
    process.standardOutput = out
    process.standardError = err
    try process.run()
    let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    let errors = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()
    return (process.terminationStatus, text, errors)
}

/// The document's table: subcommand to its options.
private func documentedSurface() throws -> [String: Set<String>] {
    let text = try String(contentsOfFile: "docs/CLI-SURFACE.md", encoding: .utf8)
    var surface: [String: Set<String>] = [:]
    for line in text.split(separator: "\n") where line.hasPrefix("| `") {
        let cells = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        guard cells.count == 2, let name = cells[0].split(separator: "`").first.map(String.init),
              cells[1].hasPrefix("`--")
        else { continue }
        surface[name] = Set(cells[1].split(separator: "`").map(String.init).filter { $0.hasPrefix("--") })
    }
    return surface
}

@Test func everyDocumentedOptionExistsAndNoOtherIfPresent() throws {
    guard FileManager.default.fileExists(atPath: cliBinary.path) else { return }
    let documented = try documentedSurface()
    #expect(documented.keys.sorted() == ["analyze", "audit", "disasm", "dump", "interface", "lab", "layout", "objc",
                                         "score", "swift-version", "xrefs"])
    for (command, options) in documented.sorted(by: { $0.key < $1.key }) {
        let help = try cli([command, "--help"])
        #expect(help.status == 0, "\(command)")
        // An option is spelled at the start of its help line, perhaps
        // after its short form: `  -f, --function <function>`.
        let found = Set(help.out.split(separator: "\n").compactMap { line -> String? in
            // Two spaces exactly: a wrapped help text is indented further.
            let trimmed = line.drop { $0 == " " }
            guard line.count - trimmed.count == 2, trimmed.hasPrefix("-") else { return nil }
            return trimmed.split(whereSeparator: { " ,".contains($0) }).first { $0.hasPrefix("--") }.map(String.init)
        }).subtracting(["--help", "--version"])
        #expect(found == options,
                "\(command): removed \(options.subtracting(found).sorted()), undocumented \(found.subtracting(options).sorted())")
    }
    // The subcommands themselves, and the three outside the promise.
    let top = try cli(["--help"]).out
    for command in documented.keys.sorted() + ["devices", "apps", "research"] {
        #expect(top.contains("\n  \(command) "), "\(command)")
    }
}

@Test func exitCodesMeanWhatTheDocumentSaysIfPresent() throws {
    let sample = "Fixtures/Sample/libSample.dylib"
    guard FileManager.default.fileExists(atPath: cliBinary.path), FileManager.default.fileExists(atPath: sample) else { return }
    let cases: [(arguments: [String], status: Int32)] = [
        // 0: the command ran, a filter that matches nothing included.
        (["disasm", sample, "--pseudo"], 0), (["dump", sample], 0), (["layout", sample], 0), (["objc", sample], 0),
        (["interface", sample], 0), (["swift-version", sample], 0), (["analyze", sample], 0), (["audit", sample], 0),
        (["disasm", sample, "-f", "no-such-function"], 0), (["lab", sample, "-f", "no-such-function"], 0),
        // 1: the command failed, and a result the caller asked to hear of.
        (["disasm", "/no/such/file"], 1), (["dump", "/no/such/file"], 1), (["disasm", "README.md"], 1),
        (["disasm", sample, "--memory-budget", "1"], 1),
        (["audit", "Fixtures/Sample/libAsyncFns.dylib", "--fail-on-findings"], 1),
        // 2: audit and lab could not run on their input.
        (["audit", "/no/such/file"], 2), (["lab", "/no/such/file", "-f", "x"], 2),
        // 64: the command line is wrong.
        (["disasm", sample, "--no-such-option"], 64),
        // A lookup answers in text: asking it for JSON is refused, not ignored.
        (["layout", sample, "--at", "0x10"], 0), (["layout", sample, "--at", "0x10", "--json"], 64), (["lab", sample], 64), (["disasm", sample, "--memory-budget", "x"], 64),
    ]
    for (arguments, status) in cases where arguments.allSatisfy({ !$0.hasPrefix("Fixtures/") || FileManager.default.fileExists(atPath: $0) }) {
        let result = try cli(arguments)
        #expect(result.status == status, "\(arguments): \(result.status), \(result.err.prefix(200))")
        // A failure says why on standard error. Findings the caller asked
        // to hear of are the report itself, on standard output.
        if status != 0, !arguments.contains("--fail-on-findings") { #expect(!result.err.isEmpty, "\(arguments)") }
    }
    // The document names each code this pins.
    let text = try String(contentsOfFile: "docs/CLI-SURFACE.md", encoding: .utf8)
    for code in ["| 0 |", "| 1 |", "| 2 |", "| 3 |", "| 64 |"] { #expect(text.contains(code), "\(code)") }
}
