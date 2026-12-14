import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L01-a, a guard. The card expected a Float16 result widened for a
/// C `double` to decline, because one list of whole-float result types
/// leaves Float16 out. It does not: the shared lowering already makes a
/// Float16 one FP register, and the call renders at every level. What must
/// keep declining is a pair's first field, which is v0 too.
/// halfforward.swift states the true behaviour.
private let images = ["libHalfForward.dylib", "libHalfForward.opt.dylib", "libHalfForward.size.dylib"]

private func views(_ name: String, in image: String) async throws -> [String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    let function = try #require(functions.first { $0.displayName.hasPrefix("HalfForward.\(name)(") })
    return [function.renderStructured(), function.renderPseudo()]
}

@Test(arguments: images)
func aFloat16ResultWidenedForACFunctionKeepsItsProducerIfPresent(image: String) async throws {
    let optimized = image != images[0]
    let expected = [
        ("forwardHalf", optimized ? "log(Double(HalfForward.half(arg0)))" : "log(Swift.Double.init(HalfForward.half(arg0)))"),
        ("forwardSingle", optimized ? "log(Double(HalfForward.single(arg0)))" : "log(Swift.Double.init(HalfForward.single(arg0)))"),
        ("forwardNarrow", optimized ? "logf(Float(HalfForward.half(arg0)))" : "logf(Swift.Float.init(HalfForward.half(arg0)))"),
    ]
    for (caller, text) in expected {
        guard let views = try await views(caller, in: image) else { return }
        for view in views {
            #expect(view.contains(text), Comment(rawValue: "\(image) \(caller)\n\(view)"))
            #expect(view.components(separatedBy: "HalfForward.").count == 3, Comment(rawValue: "\(image) \(caller)\n\(view)"))
        }
    }
}

/// v0 after a call that returns two FP registers is one field of the
/// result. The producer stays a statement and the operand is `?`.
@Test(arguments: images)
func aPairsFirstFieldIsNotItsProducersWholeResultIfPresent(image: String) async throws {
    for (caller, producer) in [("firstOfPair", "halfPair"), ("secondOfPair", "halfPair"), ("firstOfFloats", "floatPair")] {
        guard let views = try await views(caller, in: image) else { return }
        for view in views {
            // Optimized, identical bodies fold: one caller is a branch to another.
            guard view.contains("log(") else { continue }
            #expect(view.contains("HalfForward.\(producer)(arg0)\n"), Comment(rawValue: "\(image) \(caller)\n\(view)"))
            #expect(!view.contains("(HalfForward.\(producer)("), Comment(rawValue: "\(image) \(caller)\n\(view)"))
        }
    }
}
