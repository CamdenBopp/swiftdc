import Foundation
import Testing
@testable import SwiftDecompilerCore

/// mergedtail.swift: `countA() -> Int` is `adrp/add x0, &gA; b merged
/// countA()`. What the merged body leaves in x0 is its result.
@Test func aBranchToAMergedBodyReturnsItsResultIfPresent() async throws {
    let path = "Fixtures/Sample/libMergedTail.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let expected = [
        "MergedTail.countA() -> Swift.Int": "return merged ….countA(&MergedTail.gA)",
        // The merged name is countA's. countB returns through it all the same.
        "MergedTail.countB() -> Swift.Int": "return merged ….countA(&MergedTail.gB)",
        // Nothing declared, nothing returned.
        "MergedTail.touchA() -> ()": "merged ….touchA(&MergedTail.gA)",
        "MergedTail.touchB() -> ()": "merged ….touchA(&MergedTail.gB)",
        // A tuple of two words comes back in x0 and x1, through the branch.
        "MergedTail.wideA() -> (Swift.Int, Swift.Int)": "return merged ….wideA(&MergedTail.gA)",
        "MergedTail.wideB() -> (Swift.Int, Swift.Int)": "return merged ….wideA(&MergedTail.gB)",
    ]
    for (name, statement) in expected.sorted(by: { $0.key < $1.key }) {
        let function = try #require(functions.first { $0.demangledName == name }, "\(name)")
        for text in [function.renderPseudo(), function.renderStructured()] {
            let body = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.contains("merged") && !$0.hasSuffix("{") && !$0.hasSuffix(":") && !$0.hasPrefix("//") }
            #expect(body == [statement], "\(name): \(text)")
        }
    }
}

@Test func onlyAMergedBodysNameIsOne() {
    #expect(Disassembler.isMergedBody("merged MergedTail.countA() -> Swift.Int"))
    #expect(!Disassembler.isMergedBody("MergedTail.countA() -> Swift.Int"))
    // A module that happens to be called `merged`.
    #expect(!Disassembler.isMergedBody("merged.countA() -> Swift.Int"))
    // A closure inside one is its own body.
    #expect(!Disassembler.isMergedBody("closure #1 () -> Swift.Int in merged MergedTail.countA() -> Swift.Int"))
}

/// A tail call to an ordinary function of the same tuple type hands on
/// every result register: `pairVia(Int) -> (Int, Int)` is `add x0, x0,
/// #1; b pairMake` and read as a call whose result was dropped.
@Test func aTailCallReturnsATupleOfRegistersIfPresent() async throws {
    let path = "Fixtures/Sample/libMergedTail.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func body(_ prefix: String) throws -> [String] {
        let function = try #require(functions.first { ($0.demangledName ?? "").hasPrefix(prefix) }, "\(prefix)")
        return function.renderStructured().components(separatedBy: "\n").dropFirst()
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "}" }
    }
    #expect(try body("MergedTail.pairVia(") == ["return MergedTail.pairMake((arg0 + 1))"])
    // One integer and one floating-point register.
    #expect(try body("MergedTail.mixedVia(") == ["return MergedTail.mixedMake((arg0 + 2))"])
    // A String element is two words of a layout not modelled: not claimed.
    #expect(try body("MergedTail.labelVia(") == ["MergedTail.labelMake((arg0 + 4))"])
}

@Test func onlyATupleOfUpToFourScalarsIsARegisterTuple() {
    #expect(SwiftLowering.isRegisterTuple("(Swift.Int, Swift.Int)"))
    #expect(SwiftLowering.isRegisterTuple("(a: Swift.Int, b: Swift.Double)"))
    #expect(SwiftLowering.isRegisterTuple("(Swift.Int, Swift.Int, Swift.Int, Swift.Int)"))
    // Five words go through x8.
    #expect(!SwiftLowering.isRegisterTuple("(Swift.Int, Swift.Int, Swift.Int, Swift.Int, Swift.Int)"))
    #expect(!SwiftLowering.isRegisterTuple("(Swift.String, Swift.Int)"))
    #expect(!SwiftLowering.isRegisterTuple("(Swift.Int, ())"))
    #expect(!SwiftLowering.isRegisterTuple("(Swift.Int) -> Swift.Int"))
    #expect(!SwiftLowering.isRegisterTuple("Swift.Int"))
}
