import Foundation
import Testing
@testable import SwiftDecompilerCore

private let globalBlockImages = ["O0", "O1", "O2", "Os"].flatMap { level in
    ["libObjCGlobalBlocks.\(level).dylib", "libObjCGlobalBlocks.\(level).stripped.dylib"]
}

/// A global block is named only when its fixed Mach-O header proves the ISA,
/// global flag, invoke function start, and descriptor size. objcglobalblocks.m
/// supplies one control for each missing fact.
@Test(arguments: globalBlockImages)
func fixedGlobalBlockHeadersNameTheirInvokeIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    let bodies = Dictionary(functions.map { ($0.displayName, $0.renderPseudo()) },
                            uniquingKeysWith: { first, _ in first })
    func body(_ name: String) throws -> String { try #require(bodies["_\(name)"], "\(image): \(name)") }
    for name in ["pass_dispatch", "pass_enumerate", "pos_hand_built"] {
        let text = try body(name)
        #expect(text.contains("block("), "\(image) \(name):\n\(text)")
    }
    if image.contains(".O0.") {
        for name in ["call_global_const", "call_direct"] {
            let text = try body(name)
            #expect(text.contains("block("), "\(image) \(name):\n\(text)")
        }
    }
    for name in ["call_global_var", "neg_fake_isa", "neg_invoke_in_data", "neg_invoke_mid_function",
                 "neg_flags_not_global", "neg_descriptor_too_small", "neg_writable_literal",
                 "neg_interior_address", "neg_flags_are_a_fixup", "neg_writable_descriptor",
                 "neg_stack_class_isa"] {
        let text = try body(name)
        #expect(!text.contains("block("), "\(image) \(name):\n\(text)")
    }
    let dispatch = try body("pass_dispatch")
    // The queue is `arg0` where its spill is followed (-O0), `?` elsewhere.
    #expect(dispatch.contains("dispatch_async(?, block(") || dispatch.contains("dispatch_async(arg0, block("),
            "\(image):\n\(dispatch)")
    let enumerate = try body("pass_enumerate")
    #expect(enumerate.contains("enumerateObjectsUsingBlock:block("), "\(image):\n\(enumerate)")
}

/// The renderer has no name for the middle of `fake_invoke`, so check the
/// resolver's function-start gate directly as well as its visible output.
@Test func globalBlockInvokeRequiresAFunctionStartIfPresent() throws {
    let path = "Fixtures/Sample/libObjCGlobalBlocks.O0.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let image = try BinaryLoader.load(path: path)
    var resolver = Disassembler.ReferenceResolver(names: [:], stringRanges: [],
        machO: image, demangleSymbol: { _ in nil })
    resolver.fileRanges = FileBackedRanges(standalone: image)
    func address(_ name: String) throws -> UInt64 {
        UInt64(try #require(image.symbols.first { $0.name == "_\(name)" }, "\(name)").offset)
    }
    #expect(try resolver.globalBlockInvoke(at: address("hand_block")) == address("fake_invoke"))
    #expect(try resolver.globalBlockInvoke(at: address("mid_invoke_block")) == nil)
    #expect(try resolver.globalBlockInvoke(at: address("writable_block")) == nil)
}

/// objcglobalblocks_other.c: a literal whose isa binds another library's
/// `_NSConcreteGlobalBlock` is no block the runtime knows.
@Test func anotherLibrarysBlockClassSymbolNamesNoBlockIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCGlobalBlocksOther.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func body(_ name: String) throws -> String {
        try #require(functions.first { $0.symbol == "_\(name)" }, "\(name)").renderStructured()
    }
    let other = try body("neg_other_library")
    #expect(other.contains("fake_take(") && !other.contains("block("), Comment(rawValue: other))
    // The call shows no argument (`fake_take(…)`), so ask the resolver too.
    let image = try BinaryLoader.load(path: path)
    var resolver = Disassembler.ReferenceResolver(names: [:], stringRanges: [],
        machO: image, demangleSymbol: { _ in nil })
    resolver.fileRanges = FileBackedRanges(standalone: image)
    let literal = UInt64(try #require(image.symbols.first { $0.name == "_other_block" }).offset)
    #expect(resolver.globalBlockInvoke(at: literal) == nil)
}
