import Foundation
import Testing
@testable import SwiftDecompilerCore

/// `default argument 1 of scale(_:by:)` is a generator with no parameters
/// (the compiler lowers it `define … i64 @"…fA0_"()`), but its name holds
/// scale's parameter list, and x0 and x1 were seeded as its arguments.
/// Found by checking entry seeds against the compiler's lowering
/// (Tools/ghidra-compare/interface_oracle.py: 19 such entries).
@Test func aDefaultArgumentGeneratorHasNoParametersIfPresent() async throws {
    let path = "Fixtures/Sample/libDefaultArgument.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let generator = try #require(functions.first { $0.displayName.hasPrefix("default argument 1 of DefaultArgument.scale") })
    #expect(Disassembler.swiftScalarArgumentRegisters(of: generator) == nil)
    #expect(generator.renderStructured().contains("return 7"), Comment(rawValue: generator.renderStructured()))
    // The function it belongs to keeps its own parameters.
    let scale = try #require(functions.first { $0.displayName.hasPrefix("DefaultArgument.scale(") })
    #expect(Disassembler.swiftScalarArgumentRegisters(of: scale) == ["x0": 0, "x1": 1])
}

/// A defaulted parameter is an argument the binary passes. `use` calls
/// `scale(x)` with `by:` defaulted: `bl <generator>; mov x1, x0; bl scale`.
/// It printed `scale(_:by:)(arg0)`, a call with one argument.
@Test func aDefaultedArgumentKeepsItsPlaceIfPresent() async throws {
    let path = "Fixtures/Sample/libDefaultArgument.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let use = try #require(functions.first { $0.displayName.hasPrefix("DefaultArgument.use(") })
    for text in [use.renderStructured(), use.renderPseudo()] {
        #expect(text.contains("DefaultArgument.scale(_:by:)(arg0, default argument 1)"), Comment(rawValue: text))
    }
}

/// The short form is for the function the generator belongs to. Anything
/// else keeps the generator's name, and neither is dropped from the list,
/// wherever it stands.
@Test func aDefaultArgumentIsShortOnlyInItsOwnFunctionsList() {
    let load = "Swift.UnsafeRawPointer.load<A>(fromByteOffset: Swift.Int, as: A.Type) -> A"
    let offset = "default argument 0 of Swift.UnsafeRawPointer.load<A>(fromByteOffset:as:)()"
    #expect(DisassembledFunction.strippingGenericPlumbing([offset, "Swift.UInt8.self"], callee: load)
        == ["default argument 0", "Swift.UInt8.self"])
    // By the printed name alone, as a nested call's text gives it.
    #expect(DisassembledFunction.strippingGenericPlumbing(
        [offset, "x"], calleeText: "let r0 = Swift.UnsafeRawPointer.load<A>(fromByteOffset:as:)") == ["default argument 0", "x"])
    // Last in the list, and after a trailing metadata argument is taken.
    let scale = "M.scale(_: Swift.Int, by: Swift.Int) -> Swift.Int"
    #expect(DisassembledFunction.strippingGenericPlumbing(
        ["arg0", "default argument 1 of M.scale(_:by:)(arg0)", "type metadata for Swift.Int"], callee: scale)
        == ["arg0", "default argument 1"])
    // In a call nested in another's list, by the name before its group.
    #expect(DisassembledFunction.strippingNestedPlumbing("f(M.scale(_:by:)(arg0, default argument 1 of M.scale(_:by:)()))")
        == "f(M.scale(_:by:)(arg0, default argument 1))")
    // Another function's default is not this one's parameter 1.
    let other = "default argument 1 of M.other(_:by:)()"
    #expect(DisassembledFunction.strippingGenericPlumbing(["arg0", other], callee: scale) == ["arg0", other])
    #expect(DisassembledFunction.strippingGenericPlumbing([other, "arg0"]) == [other, "arg0"])
    // The short form is stable under a second pass.
    #expect(DisassembledFunction.strippingGenericPlumbing(["arg0", "default argument 1"], callee: scale) == ["arg0", "default argument 1"])
    #expect(DisassembledFunction.defaultArgumentGenerator("default argument 1") == nil)
    #expect(DisassembledFunction.defaultArgumentGenerator("default argument x of M.f()()") == nil)
    #expect(DisassembledFunction.defaultArgumentGenerator("default argument 2 of M.f(_:)(a, g(b))")?.function == "M.f(_:)")
}
