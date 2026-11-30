import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A function with more formals than argument registers. The first formal
/// that no longer fit its bank made the entry decline every formal, so
/// `nine(_ p0: Int, …, _ p8: Int)`, `p0 &- p7`, rendered `return ?`. A
/// register is assigned from the formals ahead of it alone: the ones that
/// fit are where they were. ninthformal.swift states each true result.
private let images = ["libNinthFormal.dylib", "libNinthFormal.size.dylib"]

private func text(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first {
        $0.displayName.hasPrefix("NinthFormal.\(name)(") || $0.displayName.hasPrefix("NinthFormal.\(name)<")
    }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// Each kind of formal that can overflow leaves the ones before it placed.
@Test(arguments: images)
func theFormalsBeforeAnOverflowKeepTheirRegistersIfPresent(image: String) async throws {
    guard let nine = try await text("nine", in: image) else { return }
    #expect(nine == "return (arg0 - arg7)")
    #expect(try await text("ten", in: image) == (image.contains("size") ? "return (arg1 + (arg1 << 1))" : "return (3 * arg1)"))
    #expect(try await text("nineDoubles", in: image) == "return (arg0 - arg7)")
    #expect(try await text("withGeneric", in: image) == "return (arg3 + 1)")
    #expect(try await text("withShape", in: image) == "return (arg4 + 2)")
    #expect(try await text("withNamed", in: image) == "return (arg5 + 3)")
    #expect(try await text("withTwo", in: image) == "return (arg6 + 4)")
    // Exactly eight is as it was.
    #expect(try await text("eight", in: image) == (image.contains("size") ? "return (arg6 ^ arg2)" : "return (arg2 ^ arg6)"))
}

/// The formal on the stack is not named: nothing here reads the caller's
/// outgoing area, and no register holds it.
@Test(arguments: images)
func aStackFormalIsNotNamedIfPresent(image: String) async throws {
    guard let ninth = try await text("ninth", in: image) else { return }
    #expect(ninth == "return ?")
    #expect(!ninth.contains("arg8"))
}

/// A call's layout must be whole: only an entry keeps a prefix.
@Test func onlyAnEntryKeepsAProvenPrefix() {
    let function = DisassembledFunction(
        symbol: "_$s1M4nineyS2i_S8itF",
        demangledName: "M.nine(Swift.Int, Swift.Int, Swift.Int, Swift.Int, Swift.Int, Swift.Int, Swift.Int, Swift.Int, Swift.Int) -> Swift.Int",
        startAddress: 0, instructions: [], source: .symbol)
    let kept = Disassembler.swiftArgumentRegisters(of: function, keepingProvenPrefix: true)
    #expect(kept?.scalars == Dictionary(uniqueKeysWithValues: (0 ..< 8).map { ("x\($0)", $0) }))
    #expect(Disassembler.swiftArgumentRegisters(of: function, keepingProvenPrefix: false) == nil)
}
