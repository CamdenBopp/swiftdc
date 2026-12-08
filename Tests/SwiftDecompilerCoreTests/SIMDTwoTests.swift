import Foundation
import Testing
@testable import SwiftDecompilerCore

private let simdTwoImages = ["Onone", "O", "Osize"].map { "Fixtures/Sample/libSIMDTwo.\($0).dylib" }

private func structured(_ name: String, in path: String) async throws -> String? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return try #require(functions.first { $0.displayName.hasPrefix("SIMDTwo.\(name)") }, "no \(name)").renderStructured()
}

/// simdtwo.swift at three levels. A SIMD2<Float> is one `<2 x float>` in
/// d0: the formal after it is the next register of its bank, k in x0 and
/// d in d1. With the vector unplaced every later formal read `?`:
/// `afterD` was `return ?` and `callScale` `scale(?, ?)`.
@Test(arguments: simdTwoImages)
func theFormalsAfterASIMD2FloatArePlacedIfPresent(path: String) async throws {
    let onone = path.hasSuffix("Onone.dylib")
    guard let afterD = try await structured("afterD(", in: path),
          let callScale = try await structured("callScale(", in: path),
          let useMade = try await structured("useMade(", in: path) else { return }
    // At -O the body is a clone without the vector, called with d.
    let afterDTruth = onone ? "return (arg1 * 2.0)"
        : path.hasSuffix("Osize.dylib") ? "return (arg1 + arg1)" : "of SIMDTwo.afterD(arg1)"
    #expect(afterD.contains(afterDTruth), Comment(rawValue: afterD))
    #expect(callScale.contains("scale(?, (arg0 + 1))") || callScale.contains("scale((arg0 + 1))"),
            Comment(rawValue: callScale))
    #expect(useMade.contains("SIMDTwo.makePair(arg0, 2.0)"), Comment(rawValue: useMade))
    if !path.hasSuffix("O.dylib") || onone {
        // -O calls a clone without the vector; the others pass it.
        guard let callAfterD = try await structured("callAfterD(", in: path) else { return }
        #expect(callScale.contains("SIMDTwo.scale(?, (arg0 + 1))"), Comment(rawValue: callScale))
        #expect(callAfterD.contains("SIMDTwo.afterD(?, (arg0 + 1.0))"), Comment(rawValue: callAfterD))
    }
}

/// No lane is the vector, and the vector is never a scalar result; a
/// SIMD4<Float> is not claimed.
@Test(arguments: simdTwoImages)
func aSIMD2FloatIsNeverAScalarIfPresent(path: String) async throws {
    guard let lane = try await structured("lane0(", in: path),
          let made = try await structured("makePair(", in: path),
          let four = try await structured("four(", in: path) else { return }
    for text in [lane, made, four] {
        #expect(text.contains("return ?"), Comment(rawValue: text))
        #expect(!text.contains("arg0") && !text.contains("arg1"), Comment(rawValue: text))
    }
}

/// The classification on its own: one vector register, not a float.
@Test func aSIMD2FloatLowersToOneVectorRegister() {
    #expect(SwiftLowering.of("Swift.SIMD2<Swift.Float>") == .oneVector)
    #expect(SwiftLowering.of("Swift.SIMD4<Swift.Float>") == .unknown)
    #expect(SwiftLowering.of("Swift.Float") == .oneFloat)
}
