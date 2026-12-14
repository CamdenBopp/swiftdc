import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A C function with no signature takes its arguments from what its body
/// proves it reads. A message send reads its receiver, so x0 still holding
/// the incoming value at a send is the first argument: selxrefs.m's
/// `long viaStub(SX *o) { return [o ping:1] + 2; }` sent to `?`.

private let sendReceiverImages = ["libSelXrefs.dylib", "libSelXrefs.arm64e.dylib"]

private let expectedSends = [
    "_viaStub": "[arg0 ping:1]",      // through a selector stub
    "_other": "[arg0 pong]",
    "_viaSelref": "[arg0 ping:3]",    // through the objc_msgSend symbol stub
    "_tailSelref": "[arg0 ping:4]",   // a tail call
]

private func check(_ functions: [DisassembledFunction], _ label: String) throws {
    for (name, send) in expectedSends.sorted(by: { $0.key < $1.key }) {
        let function = try #require(functions.first { $0.displayName == name }, "\(label) \(name)")
        let body = function.renderStructured()
        #expect(body.contains(send), "\(label) \(name):\n\(body)")
    }
}

/// Every entry point builds the summary on its own, so each is checked.
@Test(arguments: sendReceiverImages)
func aSendToAnUntouchedFirstArgumentNamesItByEveryEntryPointIfPresent(image name: String) async throws {
    let path = "Fixtures/Sample/\(name)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let image = try BinaryLoader.load(path: path)
    let full = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    try check(full, "path")
    let array = await withStableDependencies { await Disassembler().disassemble(machO: image) }
    try check(array, "array")
    let stream = await withStableDependencies {
        await Disassembler().disassembleStreaming(machO: image, transform: { $0 })
    }
    try check(stream, "stream")
    let starts = Set(array.filter { expectedSends[$0.displayName] != nil }.map(\.startAddress))
    #expect(starts.count == expectedSends.count)
    let each = await withStableDependencies {
        await Disassembler().analyzeEachFunction(at: starts, in: image, transform: { $0 })
    }
    try check(Array(each.values), "each")
    for filter in expectedSends.keys.sorted() {
        let filtered = try await withStableDependencies {
            try await Disassembler().disassemble(path: path, functionFilter: filter)
        }
        let function = try #require(filtered.first { $0.displayName == filter })
        #expect(function.renderStructured().contains(try #require(expectedSends[filter])), "filtered \(filter)")
    }
}

/// A function that takes nothing and sends nothing to an argument gains none.
@Test(arguments: sendReceiverImages)
func aFunctionThatSendsNothingToAnArgumentGainsNoneIfPresent(image name: String) async throws {
    let path = "Fixtures/Sample/\(name)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    for name in ["_reference", "_unrelatedString"] {
        let body = try #require(functions.first { $0.displayName == name }).renderStructured()
        #expect(!body.contains("arg0"), "\(name):\n\(body)")
    }
}

/// Only libobjc's plain messenger tests the receiver in x0.
@Test func onlyTheObjCRuntimesPlainMessengerIsAMessageSend() {
    typealias Import = Disassembler.ImportedFunctionReference
    let objc = "/usr/lib/libobjc.A.dylib"
    #expect(Disassembler.isMessenger(Import(rawSymbol: "_objc_msgSend", libraryName: objc)))
    // x0 of the super messenger points at a receiver and class pair.
    #expect(!Disassembler.isMessenger(Import(rawSymbol: "_objc_msgSendSuper2", libraryName: objc)))
    #expect(!Disassembler.isMessenger(Import(rawSymbol: "_object_getClass", libraryName: objc)))
    // A namesake another library exports has no such contract.
    #expect(!Disassembler.isMessenger(Import(rawSymbol: "_objc_msgSend", libraryName: "@rpath/libOther.dylib")))
}
