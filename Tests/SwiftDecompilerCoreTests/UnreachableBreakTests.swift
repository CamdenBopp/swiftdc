import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An `if` whose two arms both leave the loop (`continue` and `break`) was
/// followed by a second `break` for the loop's exit, which nothing reaches.
/// `each_bit` in writtenflags.c is one loop with one way out.
@Test(arguments: ["Fixtures/Sample/libWrittenFlags.dylib", "Fixtures/Sample/libWrittenFlags.O1.dylib"])
func noBreakFollowsAnIfWhoseArmsBothLeaveIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler().disassemble(path: path, functionFilter: "each_bit")
    }
    let text = try #require(functions.first { $0.displayName == "_each_bit" }).renderStructured()
    #expect(text.contains("} else {\n            break\n        }\n    }\n"), Comment(rawValue: text))
    #expect(text.components(separatedBy: "break").count == 2, Comment(rawValue: text))
}

/// An arm that ends in an `if` with no `else` runs on to the loop's exit,
/// so the transfer after it stays. `Array.append(contentsOf:)` specialized
/// for a slice of `CodeBlockItemListSyntax` has that shape in the
/// libSwiftIfConfig of the toolchain: `goto L } } goto L } else {`.
@Test func theExitTransferStaysAfterAnArmThatRunsOnIfPresent() async throws {
    let locate = Process()
    locate.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
    locate.arguments = ["--find", "swiftc"]
    let output = Pipe()
    locate.standardOutput = output
    try locate.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    locate.waitUntilExit()
    try #require(locate.terminationStatus == 0)
    let compiler = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    let path = URL(fileURLWithPath: compiler).deletingLastPathComponent()
        .appendingPathComponent("../lib/swift/host/libSwiftIfConfig.dylib").standardizedFileURL.path
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default)
            .disassemble(path: path, functionFilter: "CodeBlockItemListSyntax>> of Swift.Array.append")
    }
    let function = try #require(functions.first { $0.displayName.contains("Array.append") })
    let lines = function.renderStructured().components(separatedBy: "\n")
        .map { $0.trimmingCharacters(in: .whitespaces) }
    let kept = lines.indices.dropFirst(3).dropLast(1).contains { index in
        lines[index].hasPrefix("goto loc_") && lines[index - 3] == lines[index]
            && lines[index - 2] == "}" && lines[index - 1] == "}" && lines[index + 1] == "} else {"
    }
    #expect(kept, Comment(rawValue: lines.joined(separator: "\n")))
}
