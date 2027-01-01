import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Found by fuzzing. Each changed image is a fixture with one bit
/// cleared: a code section lacks S_ATTR_PURE_INSTRUCTIONS. llvm-objdump
/// takes every symbol of such a section for data, finds no next
/// function, and prints the section from each symbol to its end.
///
/// - 2026-12-27, `libTextNotPure.dylib` (from libObjCAggregateArgs):
///   every instruction arrived three times, two blocks started at one
///   address, and the listing, `--cfg`, `--json` and `analyze` trapped:
///   "Duplicate values for key".
/// - 2027-01-01, `libReconstructionNotPure.dylib` (from
///   libReconstruction): 2,507,538 lines for 8,393 instructions, and the
///   same four commands took 114G instructions and 1,248 MB against 5.5G.
///   The output grows with functions times instructions.
/// - `libRealtimeNotPure.dylib` (from libCodeSections): the bit cleared
///   on `__realtime`, which llvm-objdump repeats the same way.
///
/// The code is the same code. llvm-objdump is not run on such an image:
/// the in-process decoder lists it, and every command says of it what
/// that decoder says of the original.

private let pairs: [(changed: String, original: String)] = [
    ("Fixtures/Sample/libTextNotPure.dylib", "Fixtures/Sample/libObjCAggregateArgs.dylib"),
    ("Fixtures/Sample/libReconstructionNotPure.dylib", "Fixtures/Sample/libReconstruction.dylib"),
    ("Fixtures/Sample/libRealtimeNotPure.dylib", "Fixtures/Sample/libCodeSections.dylib"),
]

private func present(_ pair: (changed: String, original: String)) -> Bool {
    let found = FileManager.default.fileExists(atPath: pair.changed)
        && FileManager.default.fileExists(atPath: pair.original)
    #expect(found || ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(pair.changed)")
    return found
}

@Test func anImageObjdumpWouldRepeatIsListedInProcessIfPresent() async throws {
    for pair in pairs where present(pair) {
        // The fixture is what it says: one byte differs.
        let bytes = try (
            Data(contentsOf: URL(fileURLWithPath: pair.changed)), Data(contentsOf: URL(fileURLWithPath: pair.original))
        )
        #expect(bytes.0.count == bytes.1.count && zip(bytes.0, bytes.1).filter { $0 != $1 }.count == 1)
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: pair.changed) }
        let expected = try await withStableDependencies {
            try await Disassembler().disassemble(machO: BinaryLoader.load(path: pair.original))
        }
        let throughObjdump = try await withStableDependencies {
            try await Disassembler().disassemble(path: pair.original)
        }
        #expect(!functions.isEmpty)
        for function in functions {
            let addresses = function.instructions.map(\.address)
            #expect(addresses == Array(Set(addresses)).sorted(), "\(function.displayName): an address repeats")
        }
        #expect(functions.map(\.displayName) == expected.map(\.displayName), "\(pair.changed)")
        #expect(functions.map { $0.render() } == expected.map { $0.render() }, "\(pair.changed)")
        #expect(functions.map { $0.renderStructured() } == expected.map { $0.renderStructured() }, "\(pair.changed)")
        // The two decoders print an instruction differently, so the
        // equality above says which one listed the changed image.
        #expect(throughObjdump.map { $0.render() } != expected.map { $0.render() }, "\(pair.original)")
        #expect(
            throughObjdump.flatMap { $0.instructions.map(\.address) }
                == functions.flatMap { $0.instructions.map(\.address) }, "\(pair.changed)")
    }
}

@Test func onlyACodeSectionWithoutTheAttributeIsRepeatedIfPresent() throws {
    for pair in pairs where present(pair) {
        let disassembler = Disassembler()
        let changed = try disassembler.codeSections(in: BinaryLoader.load(path: pair.changed))
        let original = try disassembler.codeSections(in: BinaryLoader.load(path: pair.original))
        #expect(Disassembler.objdumpRepeats(changed), "\(pair.changed)")
        #expect(!Disassembler.objdumpRepeats(original), "\(pair.original)")
        #expect(changed.filter { !$0.pureInstructions }.count == 1, "\(pair.changed)")
    }
    let text = CodeSection(segment: "__TEXT", name: "__text", range: 0x1000 ..< 0x2000)
    let other = CodeSection(segment: "__TEXT", name: "__realtime", range: 0x2000 ..< 0x3000, pureInstructions: false)
    #expect(!Disassembler.objdumpRepeats([]))
    #expect(!Disassembler.objdumpRepeats([text]))
    #expect(Disassembler.objdumpRepeats([text, other]))
}

@Test func everyCommandReadsTheChangedImageAsTheSameCodeIfPresent() throws {
    let binary = URL(fileURLWithPath: ".build/debug/swiftdc")
    guard FileManager.default.fileExists(atPath: binary.path) else { return }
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
    /// The instruction lines of a listing, or the address lines of JSON.
    func addresses(_ text: String) -> [Substring] {
        text.split(separator: "\n").compactMap { line in
            if line.drop(while: { $0 == " " }).hasPrefix("\"address\"") { return line }
            guard let colon = line.firstIndex(of: ":"), line.hasPrefix("  "),
                  line[..<colon].dropFirst(2).allSatisfy({ $0.isHexDigit || $0 == " " })
            else { return nil }
            return line[..<colon]
        }
    }
    // These never ran llvm-objdump: the changed image reads exactly as the original.
    let same: [[String]] = [
        ["disasm", "--pseudo"], ["disasm", "--structured"], ["objc", "--methods"], ["dump"], ["layout"],
        ["interface"], ["xrefs", "--unreferenced"], ["audit"],
    ]
    // These list the original through llvm-objdump and the changed image
    // in process: the instruction text differs, the instructions do not.
    let listed: [[String]] = [["disasm"], ["disasm", "--cfg"], ["disasm", "--json"], ["analyze"], ["analyze", "--json"]]
    for pair in pairs where present(pair) {
        for command in same + listed {
            let mine = try run([command[0], pair.changed] + command.dropFirst())
            let theirs = try run([command[0], pair.original] + command.dropFirst())
            #expect(mine.status == 0 && theirs.status == 0, "\(command): \(mine.status), \(theirs.status)")
            #expect(!mine.out.isEmpty, "\(command)")
            if same.contains(command) {
                // `audit` names the file it read.
                #expect(mine.out.replacingOccurrences(of: pair.changed, with: pair.original) == theirs.out, "\(command)")
            } else {
                #expect(!addresses(mine.out).isEmpty, "\(command)")
                #expect(addresses(mine.out) == addresses(theirs.out), "\(command) \(pair.changed)")
            }
        }
    }
}
