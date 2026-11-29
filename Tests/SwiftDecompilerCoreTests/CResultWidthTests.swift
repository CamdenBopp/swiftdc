import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F09-b. The SDK table recorded a C result only as "an integer",
/// so a narrow one had no width: `abs(atoi(p))` read `abs(?)`, an `Int32`
/// function forwarding `atoi` read `return ?`, and a Swift `Int32`
/// parameter fed by it read `take32(?)`. The declaration says `int`, and
/// the table now keeps that. cresultwidth.swift states the true behaviour.
private let images = ["libCResultWidth.dylib", "libCResultWidth.opt.dylib", "libCResultWidth.size.dylib"]
private let twins = ["libCResultTwin.dylib", "libCResultTwin.opt.dylib", "libCResultTwin.size.dylib"]

private func views(_ name: String, module: String, in image: String) async throws -> [String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    let function = try #require(functions.first { $0.displayName.hasPrefix("\(module).\(name)(") })
    return [function.renderStructured(), function.renderPseudo()]
}

@Test(arguments: images)
func aNarrowCResultIsReadAtItsDeclaredWidthIfPresent(image: String) async throws {
    let expected = [("handedToSwift", "CResultWidth.take32(atoi(arg0))"),
                    ("reinterpreted", "return (atoi(arg0) & 0xffffffff)"),
                    ("unsignedForwarded", "return arc4random_uniform(arg0)"),
                    ("widened", "return (((atoi(arg0) & 0xffffffff) << 32) >>ˢ 32)")]
    for (caller, text) in expected {
        guard let views = try await views(caller, module: "CResultWidth", in: image) else { return }
        for view in views { #expect(view.contains(text), Comment(rawValue: "\(image) \(caller)\n\(view)")) }
    }
}

/// -Onone keeps `forwarded` its own body and `abs` a call; optimized, the
/// first folds into `reinterpreted` and the second is inlined.
@Test func aNarrowCResultFeedsACIntegerParameterIfPresent() async throws {
    for (caller, text) in [("forwarded", "return atoi(arg0)"), ("chained", "return abs(atoi(arg0))")] {
        guard let views = try await views(caller, module: "CResultWidth", in: images[0]) else { return }
        for view in views { #expect(view.contains(text), Comment(rawValue: "\(caller)\n\(view)")) }
    }
}

/// A `long` is not an `int`: its low half handed on is a truncation the
/// declaration does not prove, whatever the consumer wants.
@Test(arguments: images)
func aWideCResultIsNotNarrowedByItsConsumerIfPresent(image: String) async throws {
    for caller in ["truncatedLong", "truncatedLongArgument"] {
        guard let views = try await views(caller, module: "CResultWidth", in: image) else { return }
        for view in views {
            #expect(view.contains("atol(arg0)"), Comment(rawValue: "\(image) \(caller)\n\(view)"))
            #expect(!view.contains("return atol(") && !view.contains("abs(atol("),
                    Comment(rawValue: "\(image) \(caller)\n\(view)"))
        }
    }
}

/// The same names bound to another library, and a name nothing declares.
@Test(arguments: twins)
func aCResultWidthNeedsTheDeclaringProviderIfPresent(image: String) async throws {
    for (caller, callee) in [("twinForwarded", "atoi"), ("twinChained", "atoi"),
                             ("undeclaredForwarded", "result32"), ("undeclaredChained", "result32")] {
        guard let views = try await views(caller, module: "CResultTwin", in: image) else { return }
        for view in views {
            #expect(view.contains("\(callee)("), Comment(rawValue: "\(image) \(caller)\n\(view)"))
            #expect(!view.contains("return \(callee)(") && !view.contains("take32(\(callee)("),
                    Comment(rawValue: "\(image) \(caller)\n\(view)"))
        }
    }
}

/// The table itself: one register either way, the width only when narrow.
@Test func aCPrototypeCarriesANarrowResultsDeclaredType() throws {
    let expected: [(String, String?)] = [
        ("atoi", "Swift.Int32"), ("arc4random_uniform", "Swift.UInt32"), ("atol", nil), ("strlen", nil),
        ("malloc", nil),
    ]
    for (name, type) in expected {
        let prototype = try #require(DisassembledFunction.cPrototype(of: name), "\(name)")
        #expect(prototype.result == "i", "\(name)")
        #expect(prototype.resultType == type, "\(name)")
    }
    #expect(DisassembledFunction.cPrototype(of: "free")?.result == "v")
    #expect(DisassembledFunction.cPrototype(of: "free")?.resultType == nil)
    #expect(Disassembler.declaresDirectRuntimeResult("atoi"))
}
