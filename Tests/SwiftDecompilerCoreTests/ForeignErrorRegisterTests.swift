import Foundation
import Testing
@testable import SwiftDecompilerCore

/// x21 holds a Swift error only where a call left one in an armed
/// register. Any other code keeps any value there. `cx21_size` in cx21.s
/// is `long size = 0; … if (size == 0) { cx21_mark(); … }` with `size` in
/// x21: zeroed, loaded, and tested against zero. The structurer called
/// every test of x21 an error check once the function zeroed x21
/// anywhere, so it read `if (error == nil)`. libSwiftSyntax has the same
/// shape in Swift: `ldr x21, [x8, #0x8]; cbz x21` tests a field.
@Test func aTestOfAValueWrittenToX21IsNoErrorCheckIfPresent() async throws {
    let path = "Fixtures/Sample/libCX21.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func lines(_ symbol: String) throws -> [String] {
        try #require(functions.first { $0.symbol == symbol }, "\(symbol)").renderStructured()
            .components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    }
    // A load, in the block of the test.
    let size = try lines("_cx21_size")
    #expect(size.contains("if (x21 == 0) {") && !size.contains { $0.contains("error") }, "\(size)")
    // A copy of another register, in an earlier block: the value the
    // tracer follows it to, `h`, tested twice.
    let cross = try lines("_cx21_cross")
    #expect(cross.filter { $0 == "if (arg0 != 0) {" }.count == 2 && !cross.contains { $0.contains("error") }, "\(cross)")
    // The second register of a paired load: `b`.
    let pair = try lines("_cx21_pair")
    #expect(pair.contains("if (arg1 != 0) {") && !pair.contains { $0.contains("error") }, "\(pair)")
    // Cleared, then tested after a call through a pointer: an error
    // check, by the tracer's proof. The second test reads the argument
    // back from the frame slot it was saved in.
    let caught = try lines("_cx21_caught")
    #expect(caught.filter { $0.contains("error") } == ["if (error != nil) {"], "\(caught)")
    #expect(caught.filter { $0.hasPrefix("if (") } == ["if (error != nil) {", "if (arg0 != 0) {"], "\(caught)")
}
