import Foundation
import Testing
@testable import SwiftDecompilerCore

/// In a function with no signature an `argN` is the whole register it
/// found on entry. Passed to an `int` parameter, its low 32 bits were not
/// taken as proven, so `lj(v) { longjmp(jb, (int)v); }` rendered
/// `longjmp(0x8000, ?)` over `mov x1, x0`. The Ghidra comparison's
/// 2026-11-30 re-score found it in ten frame builds, where the argument
/// had rendered before. narrowpass.c states each function's true call.
private func text(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName == name }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

@Test(arguments: ["libNarrowPass.O0.dylib", "libNarrowPass.dylib"])
func aSignaturelessArgumentPassesItsLowBitsIfPresent(image: String) async throws {
    guard let lj = try await text("_lj", in: image) else { return }
    #expect(lj.contains("longjmp(0x8000, ((arg0 << 32) >>ˢ 32))"), "\(lj)")
    let sum = try #require(try await text("_closeSum", in: image))
    #expect(sum.contains(image.contains("O0")
        ? "close((((arg0 + arg1) << 32) >>ˢ 32))"
        : "close(((((arg1 & 0xffffffff) + (arg0 & 0xffffffff)) << 32) >>ˢ 32))"), "\(sum)")
    let close = try #require(try await text("_closeIt", in: image))
    // Optimized it is a bare `b close`: a register untouched since the
    // entry is not taken for an argument there, and stays unknown.
    #expect(close.contains(image.contains("O0") ? "close(((arg0 << 32) >>ˢ 32))" : "close(?)"), "\(close)")
}

/// Only a function with no signature: a typed formal's bits above its
/// width are undefined, and an Objective-C method's arguments are typed
/// by its encoding.
@Test func onlyASignaturelessFunctionsArgumentsAreWholeWords() {
    let word = ValueType(category: .integer, width: 64, signedness: .unknownSign)
    let typed: [Int: ValueType] = [1: .unsignedInteger(8)]
    let words = Disassembler.registerWordArgumentTypes(typed, isObjCMethod: false, signatureKnown: false)
    #expect(words.count == 8)
    #expect(words[0] == word && words[7] == word && words[8] == nil)
    #expect(words[1] == .unsignedInteger(8))
    #expect(Disassembler.registerWordArgumentTypes(typed, isObjCMethod: false, signatureKnown: true) == typed)
    #expect(Disassembler.registerWordArgumentTypes(typed, isObjCMethod: true, signatureKnown: false) == typed)
    #expect(Disassembler.registerWordArgumentTypes([:], isObjCMethod: true, signatureKnown: true).isEmpty)
    // What the proof makes of it: the low 32 bits of a whole word are
    // proven, those of an untyped argument are not.
    #expect(Disassembler.cIntegerArgumentValue(.argument(0), type: "Swift.Int32", arguments: words) != .unknown)
    #expect(Disassembler.cIntegerArgumentValue(.argument(0), type: "Swift.Int32", arguments: [:]) == .unknown)
    #expect(Disassembler.cIntegerArgumentValue(.argument(1), type: "Swift.Int32", arguments: words) == .unknown)
}
