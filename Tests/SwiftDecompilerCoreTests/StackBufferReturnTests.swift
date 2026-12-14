import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A C function with no signature that leaves a run-time sized stack
/// buffer in x0 at its return says so in the return's comment, as it did
/// while the buffer was frame arithmetic: frames2.c's `vla` at -O2 read
/// `return // x0 = (local_20 - (((arg0 << 3) + 15) & -16))`, and once the
/// buffer had its own value it read a bare `return`. vlareturn.s reduces it.
@Test func aStackBufferLeftInX0IsTheUnprovenResultIfPresent() async throws {
    let path = "Fixtures/Sample/libVLAReturn.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let lines = try #require(functions.first { $0.symbol == "_vr_alloc" }).renderStructured()
        .components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    #expect(lines == ["_vr_alloc {", "vr_sink(buffer0, arg0)", "return // x0 = buffer0", "}"], "\(lines)")
}
