import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint C01-a. A function value is two words, the function and its
/// context, in two integer registers. It had no footprint, so a call left
/// it and everything after it unplaced, `apply(a, f, b)` reading
/// `apply(arg0, ?, ?)` with `b` in x3, and an entry seeded nothing after
/// it. thickfunction.swift states the true behaviour.
private let images = ["libThickFunction.dylib", "libThickFunction.opt.dylib", "libThickFunction.size.dylib"]

private func views(_ name: String, in image: String) async throws -> [String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    let function = try #require(functions.first { $0.displayName.hasPrefix("ThickFunction.\(name)(") })
    return [function.renderStructured(), function.renderPseudo()]
}

@Test(arguments: images)
func aParameterAfterAFunctionValueKeepsItsRegisterIfPresent(image: String) async throws {
    for (caller, expected) in [("forward", "ThickFunction.apply(arg0, ?, arg2)"),
                               ("forwardKept", "ThickFunction.keep(arg0, ?, arg2)")] {
        guard let views = try await views(caller, in: image) else { return }
        for text in views { #expect(text.contains(expected), Comment(rawValue: "\(image) \(caller)\n\(text)")) }
    }
}

/// The callee's own entry: its third parameter is seeded, in x3.
@Test(arguments: images)
func anEntryPlacesAParameterAfterAFunctionValueIfPresent(image: String) async throws {
    for callee in ["apply", "keep"] {
        guard let views = try await views(callee, in: image) else { return }
        for text in views { #expect(text.contains("arg2"), Comment(rawValue: "\(image) \(callee)\n\(text)")) }
    }
}

/// A named function passed as a value is still two words: its address and
/// a null context. The parameter after it is this caller's second.
@Test func aNamedFunctionPassedAsAValueTakesTwoRegistersIfPresent() async throws {
    guard let views = try await views("named", in: images[0]) else { return }
    for text in views { #expect(text.contains("ThickFunction.apply(arg0, ?, arg1)"), Comment(rawValue: text)) }
}

/// The control: a `@convention(c)` function is one pointer, and is not
/// given the two-word footprint.
@Test(arguments: images)
func aCFunctionPointerIsNotAFunctionValueIfPresent(image: String) async throws {
    guard let views = try await views("forwardC", in: image) else { return }
    // The pointer is one register and is the parameter, and the formal
    // after it is placed: `applyC(a, f, b)`.
    for text in views { #expect(text.contains("ThickFunction.applyC(arg0, arg1, arg2)"), Comment(rawValue: text)) }
}

@Test func onlyAThickFunctionValueHasTheTwoWordFootprint() {
    for type in ["(Swift.Int) -> Swift.Int", "@escaping (Swift.Int) -> Swift.Int",
                 "@Sendable (Swift.Int) async throws -> Swift.Int", "() -> ()"] {
        #expect(SwiftLowering.isThickFunctionValue(type), "\(type)")
        #expect(Disassembler.integerRegisterFootprint(ofParameterType: type) == 2, "\(type)")
    }
    #expect(!SwiftLowering.isThickFunctionValue("@convention(c) (Swift.Int) -> Swift.Int"))
    #expect(!SwiftLowering.isThickFunctionValue("@convention(block) (Swift.Int) -> Swift.Int"))
    for type in ["@convention(thin) (Swift.Int) -> Swift.Int",
                 "@differentiable(reverse) (Swift.Float) -> Swift.Float",
                 "(Swift.Int, Swift.Int)", "((Swift.Int) -> Swift.Int, Swift.Int)", "Swift.Int"] {
        #expect(!SwiftLowering.isThickFunctionValue(type), "\(type)")
        #expect(Disassembler.integerRegisterFootprint(ofParameterType: type) == nil, "\(type)")
    }
}
