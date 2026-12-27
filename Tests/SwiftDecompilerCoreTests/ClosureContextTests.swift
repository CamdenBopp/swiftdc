import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint C02-a. A partial-apply forwarder receives its closure's context
/// in x20 and loads the captures from it. Nothing seeded x20 there, so the
/// loads were unknown: `closure #1 (arg0, ?, ?)`, and optimized, a body of
/// `return ?`. closurecontext.swift states each closure's true behaviour.
private let unoptimized = "libClosureContext.dylib"
private let images = [unoptimized, "libClosureContext.opt.dylib", "libClosureContext.size.dylib"]

private func forwarder(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first {
        $0.displayName.hasPrefix("partial apply forwarder for ") && $0.displayName.contains("in ClosureContext.\(name)")
            && !$0.displayName.contains("specialization")
    }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// The captures are words of the context, by offset: x * k - j with k at
/// +0x10 and j at +0x18. No lexical name and no nominal field is invented.
@Test(arguments: images)
func aForwarderReadsItsCapturesFromItsContextIfPresent(image: String) async throws {
    guard let scaled = try await forwarder("makeScaled(", in: image) else { return }
    #expect(scaled == (image == unoptimized
        ? "closure #1 (arg0, context[0x10], context[0x18])\nreturn ?"
        : "return (-context[0x18] + (context[0x10] * arg0))"))
    let bounded = try #require(try await forwarder("makeBounded(", in: image))
    #expect(image == unoptimized
        ? bounded == "return try closure #1 (arg0, context[0x10])"
        : bounded.hasPrefix("if (context[0x10] < arg0) {"), "\(bounded)")
    // The context is never spelled `self`.
    #expect(!scaled.contains("self") && !bounded.contains("self"))
}

/// A method value's context is the captured object itself. It is passed on
/// as the method's receiver, and still called the context.
@Test(arguments: images)
func aMethodValuesContextIsNotGivenATypeIfPresent(image: String) async throws {
    guard let method = try await forwarder("makeMethod(", in: image) else { return }
    #expect(method == (image == unoptimized
        ? "implicit closure #2 (arg0, context)\nreturn ?" : "ClosureContext.Meter.add(self: context, arg0)\nreturn ?"))
    #expect(!method.contains("self.n") && !method.contains(".n"))
}

/// Left as they were: an async forwarder, a generic one, and one whose
/// formal is a struct passed as its fields.
@Test(arguments: images)
func aForwarderWithAnotherEntryConventionIsNotSeededIfPresent(image: String) async throws {
    guard let async = try await forwarder("makeAsync(", in: image) else { return }
    #expect(!async.contains("context"), "\(async)")
    let generic = try #require(try await forwarder("makeGeneric<", in: image))
    #expect(!generic.contains("context"), "\(generic)")
    let half = try #require(try await forwarder("makeHalf(", in: image))
    #expect(!half.contains("context"), "\(half)")
    // Unoptimized, the field still reaches the closure call by name;
    // optimized, the sum with the unknown capture is `return ?`.
    #expect(image == unoptimized ? half.contains("arg0.h") : half == "return ?", "\(half)")
}

/// The decision itself: only a synchronous forwarder with plain scalar
/// formals gets the context convention.
@Test func onlyAPlainSynchronousForwarderTakesTheContextConvention() {
    let plain = MethodEntryConvention.swiftFunction(scalarArguments: ["x0": 0])
    let seeded = MethodEntryConvention.swiftInstance(scalarArguments: ["x0": 0])
    #expect(Disassembler.closureContextEntry(plain, isForwarder: true, isAsync: false) == seeded)
    #expect(Disassembler.closureContextEntry(plain, isForwarder: false, isAsync: false) == plain)
    #expect(Disassembler.closureContextEntry(plain, isForwarder: true, isAsync: true) == plain)
    let generic = MethodEntryConvention.swiftFunction(scalarArguments: [:], genericMetadata: ["x1": "A"])
    #expect(Disassembler.closureContextEntry(generic, isForwarder: true, isAsync: false) == generic)
    let witnessed = MethodEntryConvention.swiftFunction(scalarArguments: [:], genericWitnessTables: ["x2": 0])
    #expect(Disassembler.closureContextEntry(witnessed, isForwarder: true, isAsync: false) == witnessed)
    let fielded = MethodEntryConvention.swiftFunction(scalarArguments: [:], argumentFields: ["v0": [0, 0]])
    #expect(Disassembler.closureContextEntry(fielded, isForwarder: true, isAsync: false) == fielded)
    #expect(Disassembler.closureContextEntry(nil, isForwarder: true, isAsync: false) == nil)
}

/// An ordinary method in the same image keeps `self`, and is no forwarder.
@Test func anOrdinaryMethodKeepsItsSelfIfPresent() async throws {
    let path = "Fixtures/Sample/\(unoptimized)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let add = try #require(functions.first { $0.displayName.hasPrefix("ClosureContext.Meter.add(") })
    #expect(!Disassembler.isPartialApplyForwarder(add))
    let text = add.renderStructured()
    #expect(text.contains("self.n") && !text.contains("context"), "\(text)")
}

/// What the analysis decided at each forwarder's entry: the plain one has
/// x20 seeded, the async one does not.
@Test(arguments: images)
func theAsyncForwardersEntryHasNoSeededContextIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    func entries(_ name: String) async throws -> [String] {
        let text = try await withStableDependencies { try await LabReport.report(path: path, function: name) }
        let lines = text.components(separatedBy: "\n")
        return lines.indices.filter { lines[$0].hasPrefix("partial apply forwarder for closure #1") }
            .map { lines[$0 + 1].trimmingCharacters(in: .whitespaces) }
    }
    #expect(try await entries("makeAsync") == ["entry  swift-function  seeds: none"])
    #expect(try await entries("makeScaled") == ["entry  swift-instance  seeds: x0=arg0 x20=self"])
}

/// Sprint C03-a, first slice. A closure of no parameters has no ordinary
/// convention to build on, so its forwarder got no context either and
/// `{ k &+ 1 }` rendered `return ?`. The capture is still untyped.
@Test(arguments: images)
func aForwarderWithNoFormalsStillHasItsContextIfPresent(image: String) async throws {
    guard let constant = try await forwarder("makeConstant(", in: image) else { return }
    #expect(image == unoptimized
        ? constant == "closure #1 (context[0x10])\nreturn ?"
        : constant == "return (context[0x10] + 1)", "\(constant)")
}

@Test func onlyAForwarderOfNoFormalsIsSeededWithoutAConvention() {
    let seeded = MethodEntryConvention.swiftInstance(scalarArguments: [:])
    #expect(Disassembler.closureContextEntry(nil, isForwarder: true, isAsync: false, takesNoFormals: true) == seeded)
    #expect(Disassembler.closureContextEntry(nil, isForwarder: true, isAsync: false, takesNoFormals: false) == nil)
    // A convention that is known keeps its formals.
    let known = MethodEntryConvention.swiftFunction(scalarArguments: ["x0": 0])
    #expect(Disassembler.closureContextEntry(known, isForwarder: true, isAsync: false, takesNoFormals: true)
            == .swiftInstance(scalarArguments: ["x0": 0]))
    #expect(Disassembler.closureContextEntry(nil, isForwarder: false, isAsync: false, takesNoFormals: true) == nil)
    #expect(Disassembler.closureContextEntry(nil, isForwarder: true, isAsync: true, takesNoFormals: true) == nil)
    func function(_ symbol: String, _ name: String) -> DisassembledFunction {
        DisassembledFunction(symbol: symbol, demangledName: name, startAddress: 0, instructions: [], source: .symbol)
    }
    #expect(Disassembler.takesNoFormals(function("_$s1M4makeSiyF", "M.make() -> Swift.Int")))
    #expect(!Disassembler.takesNoFormals(function("_$s1M4makeyS2iF", "M.make(Swift.Int) -> Swift.Int")))
    // Not a mangled Swift symbol, and a name with no signature.
    #expect(!Disassembler.takesNoFormals(function("_make", "M.make() -> Swift.Int")))
    #expect(!Disassembler.takesNoFormals(function("_$s1M4makeSivg", "M.make.getter : Swift.Int")))
}
