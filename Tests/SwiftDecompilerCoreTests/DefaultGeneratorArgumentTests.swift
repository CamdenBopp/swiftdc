import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A default-argument generator declares no parameter, and its name prints
/// the list of the function it supplies a default for, so its call was
/// laid out by position. `useDefaults(n) { scale(n) &+ label(n, 4).count }`
/// read `(default argument 2 of label(_:_:loud:)(r0) & 1)` at -Onone, -O
/// and -Osize: x0 as `scale` left it, which the generator never reads.
/// defaultgenleftover.swift states each function's value.

@Test func aGeneratorOfATopLevelFunctionHasNoOwner() {
    #expect(Disassembler.defaultArgumentGeneratorOwner(
        "default argument 2 of M.label(_: Swift.Int, _: Swift.Int, loud: Swift.Bool) -> Swift.String") == "")
    #expect(Disassembler.defaultArgumentGeneratorOwner(
        "default argument 1 of lib.scale(_: Swift.Int, by: Swift.Int) -> Swift.Int") == "")
}

@Test func aGeneratorOfAMemberNamesItsType() {
    #expect(Disassembler.defaultArgumentGeneratorOwner(
        "default argument 1 of M.Counter.bump(_: Swift.Int, loud: Swift.Bool) -> Swift.Int") == "M.Counter")
    #expect(Disassembler.defaultArgumentGeneratorOwner(
        "default argument 0 of static M.Outer.Inner.make(k: Swift.Int) -> Swift.Int") == "M.Outer.Inner")
}

@Test func aGeneratorThatMayTakeSomethingHasNoProvenOwner() {
    // A generic function's generator takes its parameters' metadata.
    #expect(Disassembler.defaultArgumentGeneratorOwner(
        "default argument 1 of M.pick<A>(_: A, or: Swift.Int) -> Swift.Int") == nil)
    #expect(Disassembler.defaultArgumentGeneratorOwner(
        "default argument 1 of M.Counter.pick<A>(_: A, or: Swift.Int) -> Swift.Int") == nil)
    // An extension may extend a generic type.
    #expect(Disassembler.defaultArgumentGeneratorOwner(
        "default argument 0 of (extension in M):Swift.Array.padded(to: Swift.Int) -> Swift.Int") == nil)
    // Only a generator: the function itself has its own layout.
    #expect(Disassembler.defaultArgumentGeneratorOwner(
        "M.label(_: Swift.Int, _: Swift.Int, loud: Swift.Bool) -> Swift.String") == nil)
    #expect(Disassembler.defaultArgumentGeneratorOwner("default argument 1") == nil)
}

@Test func aDefaultArgumentGeneratorCallShowsNoLeftoverRegisterIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libDefaultGenLeftover.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("DefaultGenLeftover.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // A function at the top level of its module: the name proves it.
            let defaults = try body("useDefaults(", flat: flat)
            #expect(
                defaults.contains("(default argument 2 of DefaultGenLeftover.label(_:_:loud:)() & 1)"),
                Comment(rawValue: defaults))
            #expect(!defaults.contains("label(_:_:loud:)(r0)"), Comment(rawValue: defaults))
            // A member of a class this image describes as not generic.
            let member = try body("useMember(", flat: flat)
            #expect(
                member.contains("(default argument 1 of DefaultGenLeftover.Counter.bump(_:loud:)() & 1)"),
                Comment(rawValue: member))
            #expect(!member.contains("bump(_:loud:)(r0)"), Comment(rawValue: member))
            // Another image's generator, with no body here.
            let imported = try body("useImported(", flat: flat)
            #expect(imported.contains("default argument 1 of lib.scale(_:by:)()"), Comment(rawValue: imported))
            #expect(!imported.contains("lib.scale(_:by:)(r0)"), Comment(rawValue: imported))
            // The control: a function that lists no formal is unchanged.
            let control = try body("useControl(", flat: flat)
            #expect(control.contains("DefaultGenLeftover.seedPlusOne()"), Comment(rawValue: control))
        }
    }
}
