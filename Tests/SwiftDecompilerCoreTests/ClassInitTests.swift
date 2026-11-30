import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F03-a. classinit.swift states each initializer's true behaviour.
private let unoptimized = "libClassInit.dylib"
private let images = [unoptimized, "libClassInit.opt.dylib", "libClassInit.size.dylib"]

private func text(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("ClassInit.\(name)") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// A class's initializing entry receives the new object in x20, stores
/// through it and returns it. Nothing seeded it there: `Plain.init` read
/// `mem64[x20 + 0x10] = arg0; mem64[x20 + 0x18] = x8` and `return ?`.
@Test(arguments: images)
func aClassInitializerStoresThroughItsObjectIfPresent(image: String) async throws {
    guard let plain = try await text("Plain.init(", in: image) else { return }
    let pair = try #require(try await text("Pair.init(Swift.Int, Swift.Int", in: image))
    let inner = try #require(try await text("Outer.Inner.init(", in: image))
    let outer = try #require(try await text("Outer.init(", in: image))
    if image == unoptimized {
        #expect(plain == "self.n = arg0\nself.m = (3 * arg0)\nreturn self")
        #expect(pair == "self.sum = (arg0 + arg1)\nreturn self")
        #expect(outer == "self.first = 1\nself.second = 2\nreturn self")
    } else {
        // At -Osize the epilogue, with its `mov x0, x20`, is outlined.
        let exit = image.contains("size") ? "OUTLINED_FUNCTION_4()" : "return self"
        #expect(plain == "(self.n, self.m) = (arg0, (arg0 + (arg0 << 1)))\n\(exit)")
        #expect(pair == "self.sum = (arg1 + arg0)\n\(exit)")
        #expect(outer == "(self.first, self.second) = (1, 2)\nreturn self")
    }
    // The object of a nested class's initializer is that class's, never
    // the enclosing one's: no field of Outer is stored.
    #expect(!inner.contains("first") && !inner.contains("second") && inner.contains("self"), "\(inner)")
}

/// The allocating entry holds the metatype in x20, a struct's initializer
/// no object at all, and a failable initializer returns an optional: none
/// is given an instance.
@Test(arguments: images)
func onlyAnInitializingClassEntryHasAnObjectIfPresent(image: String) async throws {
    guard let allocating = try await text("Plain.__allocating_init(", in: image) else { return }
    #expect(!allocating.contains("self."), "\(allocating)")
    #expect(allocating.contains("swift_allocObject(?, 32, 7)"), "\(allocating)")
    for name in ["Lone.init(", "Outer.Value.init(", "Pair.init(positive:"] {
        let body = try #require(try await text(name, in: image))
        #expect(!body.contains("self"), "\(name): \(body)")
    }
}

/// The helper: the function's own mangled name, an initializing entry, a
/// class by metadata, and the result that same class.
@Test func aClassInitializerIsProvenByNameKindAndMetadata() {
    let classes = ClassTypeIndex(qualifiedClassNames: ["M.C", "M.Outer.Inner"])
    func selfType(_ name: String, symbol: String = "_$s1M1CCyACSicfc") -> String? {
        let function = DisassembledFunction(symbol: symbol, demangledName: name, startAddress: 0,
                                            instructions: [], source: .symbol)
        return Disassembler.classInitializerSelfType(of: function, classTypeIndex: classes)
    }
    #expect(selfType("M.C.init(Swift.Int) -> M.C") == "C")
    #expect(selfType("M.Outer.Inner.init(Swift.Int) -> M.Outer.Inner") == "Inner")
    #expect(selfType("M.C.init() -> M.C") == "C")
    // Not a class by metadata; not this function's own Swift symbol.
    #expect(selfType("M.S.init(Swift.Int) -> M.S") == nil)
    #expect(selfType("M.Outer.init() -> M.Outer") == nil)
    #expect(selfType("M.C.init(Swift.Int) -> M.C", symbol: "_c_symbol") == nil)
    // The allocating entry, a method, a failable, throwing or async
    // initializer, a specialization, a thunk.
    #expect(selfType("M.C.__allocating_init(Swift.Int) -> M.C") == nil)
    #expect(selfType("M.C.run(Swift.Int) -> M.C") == nil)
    #expect(selfType("M.C.init(Swift.Int) -> Swift.Optional<M.C>") == nil)
    #expect(selfType("M.C.init(Swift.Int) throws -> M.C") == nil)
    #expect(selfType("M.C.init(Swift.Int) async -> M.C") == nil)
    #expect(selfType("function signature specialization <Arg[0] = Dead> of M.C.init(Swift.Int) -> M.C") == nil)
    #expect(selfType("@objc M.C.init(Swift.Int) -> M.C") == nil)
    #expect(selfType("static M.C.init(Swift.Int) -> M.C") == nil)
    // A result of another class.
    #expect(selfType("M.C.init(Swift.Int) -> M.Outer.Inner") == nil)
    #expect(Disassembler.qualifiedInitializedType("M.Outer.Inner.init(Swift.Int) -> M.Outer.Inner") == "M.Outer.Inner")
    #expect(Disassembler.qualifiedInitializedType("M.Outer.Inner.run(Swift.Int) -> Swift.Int") == nil)
    #expect(Disassembler.qualifiedInitializedType("M.T.p.getter : Swift.Int") == nil)
}

