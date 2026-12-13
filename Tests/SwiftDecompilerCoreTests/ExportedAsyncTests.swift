import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A block parameter's type can carry the block's own signature,
/// `@?<v@?q>`: a Swift `@objc` method's encoding does, and so does a
/// protocol's. It is one object argument. The parser stopped at the `<`,
/// so the method had no parameter types and none of its arguments was
/// seeded.
@Test func aBlocksExtendedSignatureIsPartOfItsOneArgument() {
    // -[Exporter load:completionHandler:], as swiftc emits it.
    let load = "v32@0:8q16@?<v@?@\"NSString\"@\"NSError\">24"
    #expect(ObjCArgumentABI.parameterTypes(encoding: load, argumentCount: 2)
        == ["q", "@?<v@?@\"NSString\"@\"NSError\">"])
    #expect(ObjCArgumentABI.locations(encoding: load, argumentCount: 2) == ["x2": 0, "x3": 1])
    // The argument after the block is not shifted.
    let after = "v40@0:8@?<v@?q>16q24d32"
    #expect(ObjCArgumentABI.locations(encoding: after, argumentCount: 3) == ["x2": 0, "x3": 1, "v0": 2])
    // A block that takes a block, and a protocol-qualified object: the
    // signature ends at the `>` that closes it, not at the first one.
    let nested = "v32@0:8@?<v@?@?<v@?q>@\"<NSCopying>\">16q24"
    #expect(ObjCArgumentABI.locations(encoding: nested, argumentCount: 2) == ["x2": 0, "x3": 1])
    // A block with no signature, as before.
    #expect(ObjCArgumentABI.locations(encoding: "v32@0:8@?16q24", argumentCount: 2) == ["x2": 0, "x3": 1])
    // A signature that never closes is no encoding: nothing is seeded.
    #expect(ObjCArgumentABI.parameterTypes(encoding: "v32@0:8@?<v@?q16q24", argumentCount: 2) == nil)
    #expect(ObjCArgumentABI.locations(encoding: "v32@0:8@?<v@?q16q24", argumentCount: 2).isEmpty)
    // The same with the block last, where the count of types would fit.
    #expect(ObjCArgumentABI.parameterTypes(encoding: "v32@0:8q16@?<v@?q", argumentCount: 2) == nil)
}

/// exportedasync.swift: the thunk of an `@objc` async method copies its
/// completion handler and boxes it with the other arguments. With the
/// arguments unseeded it read `_Block_copy(?)` and stored a register.
@Test(arguments: ["Onone", "O", "Osize"])
func anExportedAsyncThunkCopiesItsCompletionHandlerIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libExportedAsync.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func lines(_ symbol: String) throws -> [String] {
        try #require(functions.first { $0.displayName == symbol }, "\(symbol)").renderStructured()
            .components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    }
    let load = try lines("-[_TtC13ExportedAsync8Exporter load:completionHandler:]")
    #expect(load.contains("_Block_copy(arg1)"), "\(load)")
    #expect(load.contains { $0.hasSuffix(" + 0x10] = arg0") || $0.contains(" + 0x10] = arg0;") }, "\(load)")
    let count = try lines("-[_TtC13ExportedAsync8Exporter countOf:completionHandler:]")
    #expect(count.contains("_Block_copy(arg1)"), "\(count)")
    let ping = try lines("-[_TtC13ExportedAsync8Exporter pingWithCompletionHandler:]")
    #expect(ping.contains("_Block_copy(arg0)"), "\(ping)")
}
