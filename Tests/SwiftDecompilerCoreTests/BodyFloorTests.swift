import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A positional layout drops its unknown tail, so a call to a callee of
/// this image whose body reads a register could show fewer arguments than
/// it takes. bufferreceiver.swift's `setFirst` calls
/// `_ArrayBuffer<Int>._consumeAndCreateNew()`, which takes its buffer,
/// `self`, in x0. The caller's x0 is a word nothing names, and the call
/// rendered `_consumeAndCreateNew()`: a method with no receiver.

@Test func aCalleeThatReadsItsSelfIsNotShownTakingNothingIfPresent() async throws {
    let path = "Fixtures/Sample/libBufferReceiver.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let setFirst = try #require(functions.first { $0.displayName.hasPrefix("BufferReceiver.setFirst(") })
    let call = try #require(setFirst.instructions.first {
        DisassembledFunction.calleeName(of: $0)?.hasSuffix("_consumeAndCreateNew() -> Swift._ArrayBuffer<A>") == true
    })
    #expect(call.callArguments == ["?"], "\(String(describing: call.callArguments))")
    let line = try #require(setFirst.renderStructured().components(separatedBy: "\n").first {
        $0.contains("_consumeAndCreateNew(")
    })
    #expect(line.hasSuffix("_consumeAndCreateNew(?)"), "\(line)")
}

/// An extension member keeps its list: the words its body reads past its
/// formals are Self's metadata and witness table, not source arguments.
/// One called from a witness takes them after its one formal, as does the
/// standard library's `Collection.map`.
@Test func hiddenGenericWordsAreNotShownAsArgumentsIfPresent() async throws {
    let extensionPath = "Fixtures/Sample/libGenExLib.Onone.dylib"
    let genericPath = "Fixtures/Sample/libImportedReceiver.dylib"
    guard FileManager.default.fileExists(atPath: extensionPath),
          FileManager.default.fileExists(atPath: genericPath) else { return }
    let extensions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: extensionPath) }
    let witness = try #require(extensions.first {
        $0.displayName.hasPrefix("protocol witness for GenExLib.Shape4.r2(Swift.Int) -> Swift.Int in conformance GenExLib.Dflt")
    })
    let r2 = witness.renderStructured()
    #expect(r2.contains("return (extension in GenExLib):GenExLib.Shape4.r2(self: ?, arg0)\n"), Comment(rawValue: r2))

    let generics = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: genericPath) }
    let oracle = try #require(generics.first { $0.displayName.hasPrefix("ImportedSelf.spanningFieldOracle(") })
    let line = try #require(oracle.renderStructured().components(separatedBy: "\n").first { $0.contains("Collection.map<") })
    #expect(line.hasSuffix(", 0)"), "\(line)")
}
