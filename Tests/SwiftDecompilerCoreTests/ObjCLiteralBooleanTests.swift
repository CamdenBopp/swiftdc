import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A boxed BOOL is a direct load of the constant object's GOT binding.
/// Loading the separately bound pointer variable is not that literal.
@Test(arguments: ["libObjCLiteralBoolean.O0.dylib", "libObjCLiteralBoolean.Os.dylib",
                  "libObjCLiteralBooleanLegacy.Os.dylib"])
func aBoxedBooleanArgumentUsesExactObjectBindIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "flPass")
    }
    let bodies = Dictionary(uniqueKeysWithValues: functions.map {
        ($0.displayName, [$0.renderStructured(), $0.renderPseudo()])
    })
    for (name, literal) in [("_flPassYes", "@YES"), ("_flPassNo", "@NO")] {
        for body in try #require(bodies[name]) {
            #expect(body.contains("take:\(literal)"), "\(image) \(name):\n\(body)")
        }
    }
    for body in try #require(bodies["_flPassPointerVariable"]) {
        #expect(!body.contains("take:@YES"), "a second load is not the direct object: \(image):\n\(body)")
    }
    // A writable global bound to the same object can be stored over.
    for body in try #require(bodies["_flPassWritableSlot"]) {
        #expect(body.contains("take:") && !body.contains("@YES"), "a writable slot is its variable: \(image):\n\(body)")
    }
    for body in try #require(bodies["_flPassOther"]) {
        #expect(!body.contains("take:@YES") && !body.contains("take:@NO"),
                "another Foundation bind is not a boolean object: \(image):\n\(body)")
    }
}

/// objcliteralboolean_other.m: the same symbol name bound from a library
/// that is not CoreFoundation is that library's symbol, not a boxed BOOL.
@Test func aSameNamedBindFromAnotherLibraryIsNoBoxedBooleanIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCLiteralBooleanOther.Os.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "flPassImpostor")
    }
    let function = try #require(functions.first { $0.displayName == "_flPassImpostor" })
    for body in [function.renderStructured(), function.renderPseudo()] {
        #expect(body.contains("take:&__kCFBooleanTrue") && !body.contains("@YES"), Comment(rawValue: body))
    }
}

/// No C signature proves a source return, but a fixed GOT load still names
/// what x0 holds at `ret`. The writable slot and similarly named objects do
/// not become boxed booleans.
@Test(arguments: ["libObjCLiteralBoolean.Os.dylib", "libObjCLiteralBooleanLegacy.Os.dylib"])
func aBoxedBooleanFixedLoadNamesTheUnknownCReturnRegisterIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "flReturn")
    }
    let bodies = Dictionary(uniqueKeysWithValues: functions.map {
        ($0.displayName, [$0.renderStructured(), $0.renderPseudo()])
    })
    for (name, literal) in [("_flReturnYes", "@YES"), ("_flReturnNo", "@NO")] {
        for body in try #require(bodies[name]) {
            #expect(body.contains("return // x0 = \(literal)"), "\(image) \(name):\n\(body)")
        }
    }
    for name in ["_flReturnPointerVariable", "_flReturnOther", "_flReturnWritableSlot",
                 "_flReturnPointerRaw", "_flReturnOtherRaw", "_flReturnWritableRaw"] {
        for body in try #require(bodies[name]) {
            #expect(!body.contains("@YES") && !body.contains("@NO"), "\(image) \(name):\n\(body)")
        }
    }
}

@Test func aSameNamedOtherLibraryReturnIsNoBoxedBooleanIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCLiteralBooleanOther.Os.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "flReturnImpostor")
    }
    for name in ["_flReturnImpostor", "_flReturnImpostorRaw"] {
        let function = try #require(functions.first { $0.displayName == name })
        for body in [function.renderStructured(), function.renderPseudo()] {
            #expect(!body.contains("@YES") && !body.contains("@NO"), Comment(rawValue: body))
        }
    }
}
