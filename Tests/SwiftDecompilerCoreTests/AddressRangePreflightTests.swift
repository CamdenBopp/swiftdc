import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Found by fuzzing (2026-12-27). MachOKit reads a section's address as
/// an `Int`, so one at or above 2^63 trapped the first reader of it: "Not
/// enough bits to represent the passed value", in the listing, both
/// pseudocode views and xrefs. A segment that wide was already refused at
/// load (WideSegmentAddressTests); a section inside an ordinary segment
/// was not.

private let original = "Fixtures/Sample/libReconstruction.dylib"
private let moved = "Fixtures/Sample/inputshape_highsection.shape"

/// A copy of the original with a 64-bit field of `__TEXT,__stubs`
/// replaced and every attribute flag set, as the fuzzer's mutant had.
private func copy(settingStubsField field: Int, to value: UInt64) throws -> URL {
    var data = try Data(contentsOf: URL(fileURLWithPath: original))
    // `__TEXT` is the first load command, at 32; its sections start at +72,
    // 80 bytes each; `__stubs` is the second. addr at +32, size at +40,
    // flags at +64.
    let section = 32 + 72 + 80
    #expect(String(decoding: data[section ..< section + 7], as: UTF8.self) == "__stubs")
    withUnsafeBytes(of: value.littleEndian) { data.replaceSubrange(section + field ..< section + field + 8, with: $0) }
    data[section + 67] = 0xff
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("wide-section-\(UUID().uuidString).dylib")
    try data.write(to: url)
    return url
}

@Test func aSectionPastInt64FailsToLoadIfPresent() throws {
    guard FileManager.default.fileExists(atPath: original), FileManager.default.fileExists(atPath: moved) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(moved)")
        return
    }
    // The fixture is the original with two bytes changed.
    let bytes = try (Data(contentsOf: URL(fileURLWithPath: moved)), Data(contentsOf: URL(fileURLWithPath: original)))
    #expect(bytes.0.count == bytes.1.count && zip(bytes.0, bytes.1).filter { $0 != $1 }.count == 2)
    do {
        _ = try BinaryLoader.load(path: moved)
        Issue.record("loaded")
    } catch {
        #expect("\(error)" == "Section __TEXT,__stubs is at 0x8000000000008e84 for 0x1bc bytes, at or above 2^63: "
            + "past the signed 64-bit addresses swiftdc computes with.")
    }
    // A reader that does no address arithmetic may still open it, and
    // the original loads.
    #expect(throws: Never.self) { _ = try BinaryLoader.load(path: moved, allowingWideAddresses: true) }
    #expect(throws: Never.self) { _ = try BinaryLoader.load(path: original) }
    // An address just below 2^63 whose range ends past it: a reader that
    // adds the size to the address would overflow.
    let long = try copy(settingStubsField: 32, to: UInt64(Int.max) - 0x10)
    defer { try? FileManager.default.removeItem(at: long) }
    do {
        _ = try BinaryLoader.load(path: long.path)
        Issue.record("loaded")
    } catch {
        #expect("\(error)".hasPrefix("Section __TEXT,__stubs is at 0x7fffffffffffffef for 0x1bc bytes, at or above 2^63"),
                "\(error)")
    }
}

/// Through every command that computes with addresses: an error on
/// standard error and exit 1 (2 for `audit` and `lab`), never a signal.
/// `dump` and `swift-version` read the image without that arithmetic.
@Test func everyCommandRefusesTheMovedSectionIfPresent() throws {
    let binary = URL(fileURLWithPath: ".build/debug/swiftdc")
    guard FileManager.default.fileExists(atPath: binary.path), FileManager.default.fileExists(atPath: moved) else { return }
    func run(_ command: [String]) throws -> (status: Int32, exited: Bool, err: String) {
        let process = Process(), err = Pipe()
        process.executableURL = binary
        process.arguments = [command[0], moved] + command.dropFirst()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = err
        try process.run()
        let message = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, process.terminationReason == .exit, message)
    }
    let commands: [[String]] = [
        ["disasm"], ["disasm", "--cfg"], ["disasm", "--json"], ["disasm", "--pseudo"], ["disasm", "--structured"],
        ["disasm", "-f", "main"], ["analyze"], ["interface"], ["objc"], ["objc", "--methods"], ["layout"],
        ["xrefs", "--unreferenced"], ["audit"], ["lab", "-f", "main"],
    ]
    for command in commands {
        let result = try run(command)
        #expect(result.exited, "\(command): signal \(result.status)")
        #expect(result.status == (["audit", "lab"].contains(command[0]) ? 2 : 1), "\(command): \(result.status)")
        #expect(result.err.contains("Section __TEXT,__stubs is at 0x8000000000008e84"), "\(command): \(result.err)")
    }
    for command in [["dump"], ["swift-version"]] {
        let result = try run(command)
        #expect(result.exited && result.status == 0, "\(command): \(result.status) \(result.err)")
    }
}
