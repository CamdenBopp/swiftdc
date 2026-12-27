import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Found by fuzzing (2026-12-27). `libTextNotPure.dylib` is
/// `libObjCAggregateArgs.dylib` with one bit changed: its `__text`
/// section lacks S_ATTR_PURE_INSTRUCTIONS. llvm-objdump then prints
/// `__text` once more for each `--section` swiftdc asks for, so every
/// instruction arrived three times, two blocks started at one address,
/// and the listing, `--cfg`, `--json` and `analyze` trapped: "Duplicate
/// values for key".
///
/// The code is the same code. Every command must say of the changed
/// image exactly what it says of the original.

private let changed = "Fixtures/Sample/libTextNotPure.dylib"
private let original = "Fixtures/Sample/libObjCAggregateArgs.dylib"

@Test func aListingPrintedMoreThanOnceIsReadOnceIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: changed), FileManager.default.fileExists(atPath: original) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(changed)")
        return
    }
    // The fixture is what it says: one byte differs.
    let bytes = try (Data(contentsOf: URL(fileURLWithPath: changed)), Data(contentsOf: URL(fileURLWithPath: original)))
    #expect(bytes.0.count == bytes.1.count && zip(bytes.0, bytes.1).filter { $0 != $1 }.count == 1)
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: changed) }
    let expected = try await withStableDependencies { try await Disassembler().disassemble(path: original) }
    #expect(!functions.isEmpty)
    for function in functions {
        let addresses = function.instructions.map(\.address)
        #expect(addresses == Array(Set(addresses)).sorted(), "\(function.displayName): an address repeats")
    }
    #expect(functions.map(\.displayName) == expected.map(\.displayName))
    #expect(functions.map { $0.render() } == expected.map { $0.render() })
    #expect(functions.map { $0.renderStructured() } == expected.map { $0.renderStructured() })
}

@Test func everyCommandSaysTheSameOfTheChangedImageIfPresent() throws {
    let binary = URL(fileURLWithPath: ".build/debug/swiftdc")
    guard FileManager.default.fileExists(atPath: binary.path), FileManager.default.fileExists(atPath: changed),
          FileManager.default.fileExists(atPath: original) else { return }
    func run(_ arguments: [String]) throws -> (status: Int32, out: String) {
        let process = Process(), out = Pipe()
        process.executableURL = binary
        process.arguments = arguments
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        try process.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, text)
    }
    let commands: [[String]] = [
        ["disasm"], ["disasm", "--cfg"], ["disasm", "--json"], ["disasm", "--pseudo"], ["disasm", "--structured"],
        ["analyze"], ["analyze", "--json"], ["objc", "--methods"], ["dump"], ["layout"], ["interface"],
        ["xrefs", "--unreferenced"], ["audit"],
    ]
    for command in commands {
        let mine = try run([command[0], changed] + command.dropFirst())
        let theirs = try run([command[0], original] + command.dropFirst())
        #expect(mine.status == 0 && theirs.status == 0, "\(command): \(mine.status), \(theirs.status)")
        // `audit` names the file it read.
        #expect(mine.out.replacingOccurrences(of: changed, with: original) == theirs.out, "\(command)")
        #expect(!mine.out.isEmpty, "\(command)")
    }
}
