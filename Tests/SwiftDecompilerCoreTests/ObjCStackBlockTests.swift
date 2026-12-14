import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Clang builds the capturing block in the frame before dispatch_async.
/// Header words reach the call at -O0 as separate stores, at -O1 as pairs,
/// and at -Os with a read-only literal flags word.
@Test(arguments: ["O0", "O1", "Os"])
func reachingStackBlockHeaderNamesOnlyProvenInvokeIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libObjCStackBlocks.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    let renders: [(DisassembledFunction) -> String] = [{ $0.renderStructured() }, { $0.renderPseudo() }]
    for render in renders {
        let bodies = Dictionary(uniqueKeysWithValues: functions.map { ($0.displayName, render($0)) })
        let positive = try #require(bodies["_sendStackBlock"])
        #expect(positive.contains("dispatch_async(arg0, block(__sendStackBlock_block_invoke))"),
                "\(level):\n\(positive)")
        for name in ["_partialHeader", "_overwrittenInvoke", "_escapedHeader",
                     "_wrongClass", "_wrongRuntimeClass", "_wrongFlags", "_wrongReserved", "_shortExtent",
                     "_oversizedExtent", "_writableExtent", "_midInvoke"] {
            let body = try #require(bodies[name])
            #expect(body.contains("dispatch_async(") && !body.contains("block("),
                    "\(level) \(name):\n\(body)")
        }
        let direct = try #require(bodies["_stackBlock"])
        #expect(direct.contains("unresolved call") && !direct.contains("block("), "\(level):\n\(direct)")
    }
}

@Test func stackBlockClassFromAnotherLibraryStaysUnnamedIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCStackBlocksOther.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    let function = try #require(functions.first { $0.displayName == "_otherLibrary" })
    for text in [function.renderStructured(), function.renderPseudo()] {
        #expect(text.contains("dispatch_async(") && !text.contains("block("), "\n\(text)")
    }
}

/// An interior target has no printable name, so the render could stay raw
/// even if the resolver wrongly accepted it. Check the resolver's gate itself.
@Test func stackBlockInvokeRequiresAFunctionStartIfPresent() throws {
    let path = "Fixtures/Sample/libObjCStackBlocks.O0.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let image = try BinaryLoader.load(path: path)
    var resolver = Disassembler.ReferenceResolver(names: [:], stringRanges: [],
        machO: image, demangleSymbol: { _ in nil })
    resolver.fileRanges = FileBackedRanges(standalone: image)
    func symbol(_ name: String) throws -> UInt64 {
        UInt64(try #require(image.symbols.first { $0.name == name }).offset)
    }
    let got = try #require(image.sections.first {
        $0.segmentName == "__DATA_CONST" && $0.sectionName == "__got"
    })
    let isaSlot = try #require(stride(from: UInt64(got.address),
        to: UInt64(got.address) + UInt64(got.size), by: 8).first { slot in
        guard let offset = image.fileOffset(of: slot),
              let bind = resolver.chainedFixups.validatedFunctionReference(at: UInt64(offset), in: image)
        else { return false }
        return bind.rawSymbol == "__NSConcreteStackBlock"
            && bind.libraryName == "/usr/lib/libSystem.B.dylib"
    })
    let invoke = try symbol("_rawInvoke")
    let descriptor = try symbol("_goodDescriptor")
    let header = StackBlockHeader(isa: .loaded(isaSlot), flagsWord: .immediate(0x40000000),
        flags: .immediate(0x40000000), reserved: .unknown,
        invoke: .address(invoke), descriptor: .address(descriptor))
    #expect(resolver.stackBlockInvoke(header, frameOffset: -64) == invoke)
    let interior = StackBlockHeader(isa: header.isa, flagsWord: header.flagsWord,
        flags: header.flags, reserved: header.reserved,
        invoke: .address(invoke + 4), descriptor: header.descriptor)
    #expect(resolver.stackBlockInvoke(interior, frameOffset: -64) == nil)
}
