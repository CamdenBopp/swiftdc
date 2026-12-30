import Foundation
import Testing
@testable import SwiftDecompilerCore

/// typeref-byte-bus-error. One changed byte in `__swift5_typeref` of
/// libSample.dylib, the zero that ends a mangled name after a symbolic
/// reference, ended every `disasm` view, `objc`, `layout`, `analyze` and
/// `xrefs` with a bus error (exit 138) for 15 of the 255 other values, on
/// the MachOSwiftSection 0.26.0 stack. The read ran past the name in the
/// metadata reader. The 0.30.0 stack (44845d77) does not, and this holds
/// it there: every value of that byte is disassembled in this process,
/// so a trap ends the test run.
///
/// The red run is the release build of e56acda2 on the mutant with value
/// 104 (docs/issues.md, 2026-12-28); the old stack cannot be built beside
/// this one to see the test itself fail.
@Test func everyValueOfATyperefTerminatorIsSurvivedIfPresent() async throws {
    let path = "Fixtures/Sample/libSample.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let original = try Data(contentsOf: URL(fileURLWithPath: path))
    // The terminator: a zero that follows a symbolic reference (0x01 and a
    // four-byte relative offset) and is followed by the next name.
    let offset = 15777
    guard original.count > offset + 1, original[offset] == 0, original[offset - 5] == 0x01 else {
        Issue.record("libSample.dylib's __swift5_typeref moved: find the terminator again (offset \(offset))")
        return
    }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("typeref-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    var survived = 0
    for value in UInt8(1) ... 255 {
        var mutant = original
        mutant[offset] = value
        let url = directory.appendingPathComponent("m\(value).dylib")
        try mutant.write(to: url)
        // An error is a graceful answer; a trap is not an answer.
        _ = try? await withStableDependencies { try await Disassembler().disassemble(path: url.path) }
        try? FileManager.default.removeItem(at: url)
        survived += 1
    }
    #expect(survived == 255)
}
