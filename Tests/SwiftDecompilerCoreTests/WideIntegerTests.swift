import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L01-f. A Swift.Int128 or UInt128 formal takes two consecutive
/// integer registers, or 16 aligned bytes of stack when only x7 is left.
/// Nothing placed it, so the formals after it were lost: `early(n, k)`,
/// which returns k + 1, rendered `return ?`. wideinteger.swift states
/// what each function returns.
private let images = ["libWideInteger.dylib", "libWideInteger.opt.dylib"]

@Test(arguments: images)
func anIntegerFormalPastAWideIntegerIsNamedIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    func body(_ name: String) throws -> String {
        let function = try #require(functions.first { $0.displayName.hasPrefix("WideInteger.\(name)(") })
        return function.renderStructured()
    }
    let optimized = image.contains(".opt")
    // Each source index counts the wide formal as one parameter.
    let expected: [(String, String)] = [
        ("early", "return (arg1 + 1)"), ("odd", "return (arg2 + arg0)"),
        ("fits", optimized ? "return (arg7 ^ (((arg1 + arg0) + (arg2 + arg3)) + (arg4 + arg5)))"
                           : "return (arg7 ^ (((((arg0 + arg1) + arg2) + arg3) + arg4) + arg5))"),
        // x7 is unused: k is the third stack word.
        ("edge", optimized ? "return (arg8 - (((arg1 + arg0) + (arg2 + arg3)) + ((arg4 + arg5) + arg6)))"
                           : "return (arg8 - ((((((arg0 + arg1) + arg2) + arg3) + arg4) + arg5) + arg6))"),
        // After i at [sp], the wide value is aligned to 16 bytes and k is at [sp, #32].
        ("deep", optimized ? "+ arg8) + (arg10 + (arg10 << 1)))" : "return (((3 * arg10) + arg8) + "),
    ]
    for (name, line) in expected {
        let render = try body(name)
        #expect(render.contains(line), "\(image) \(name):\n\(render)")
    }
    // A one-byte stack argument before the wide value: k is not placed.
    #expect(try !body("afterNarrow").contains("arg10"))
    // The whole 128-bit result is no one register.
    #expect(try !body("identity").contains("arg0"))
}

@Test func anUnprovenWideIntegerEntryRetainsOnlyItsProvenPrefix() {
    func registers(_ name: String) -> [String: Int]? {
        let function = DisassembledFunction(symbol: "_$s1M1fyyF", demangledName: name,
                                            startAddress: 0, instructions: [], source: .symbol)
        return Disassembler.swiftArgumentRegisters(of: function, keepingProvenPrefix: true)?.scalars
    }
    let word = "Swift.UInt64"
    let wide = "Swift.UInt128"
    let args = "(\(word), \(wide), \(word))"
    #expect(registers("M.f\(args) -> \(word)") == ["x0": 0, "x3": 2])
    #expect(registers("M.f\(args) throws -> \(word)") == ["x0": 0])
    #expect(registers("M.Holder.f\(args) -> \(word)") == ["x0": 0])
    #expect(registers("M.f(\(word), M.UInt128, \(word)) -> \(word)") == ["x0": 0])
    #expect(registers("M.f(\(word), M.Unknown, \(wide), \(word)) -> \(word)") == ["x0": 0])

    let before = Array(repeating: "Swift.Int", count: 7).joined(separator: ", ")
    let edge = registers("M.f(\(before), \(wide), \(word)) -> \(word)")
    #expect(edge?["x7"] == nil)
    #expect(edge?["stack@16"] == 8)
    #expect(edge?["stack@8"] == nil)

    let narrow = registers("M.f(\(before), Swift.Int, Swift.UInt8, \(wide), \(word)) -> \(word)")
    #expect(narrow?["x7"] == 7)
    #expect(narrow?["stack@16"] == nil)
    #expect(narrow?["stack@32"] == nil)
}
