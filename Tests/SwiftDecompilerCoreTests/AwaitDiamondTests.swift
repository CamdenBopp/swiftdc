import Foundation
import Testing
@testable import SwiftDecompilerCore

/// awaitdiamond.swift at -O. `diamondInt(c)` keeps c across its first
/// await, so the first resume funclet spills the callee's context beside
/// the result (`stp x22, x0, [x20, #0x10]`). That store was taken for an
/// escape of this function's own context, and the whole chain lost its
/// slots: both joins read `return ?`.
@Test func aJoinOfTwoAwaitsKeepsItsOrderAcrossASpilledCalleeContextIfPresent() async throws {
    let path = "Fixtures/Sample/libAwaitDiamond.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func views(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName == name }, "no \(name)")
        return [function.renderStructured(), function.renderPseudo()]
    }
    func resume(_ ordinal: Int, of signature: String) -> String {
        "(\(ordinal)) await resume partial function for AwaitDiamond.\(signature) async -> Swift.Int"
    }
    let expected = [
        (resume(2, of: "diamondInt(Swift.Int)"), "return ((awaited1 - awaited2) + 202)"),
        (resume(3, of: "diamondInt(Swift.Int)"), "return ((awaited1 - awaited3) + 202)"),
        (resume(2, of: "oneArmInt(Swift.Int)"), "return ((awaited1 - awaited2) + 204)"),
        // Nothing but the first result is kept: no spill, and these already read so.
        (resume(2, of: "diamondOnResult()"), "return ((awaited1 - awaited2) + 203)"),
        (resume(3, of: "diamondOnResult()"), "return ((awaited1 - awaited3) + 203)"),
        // A Bool is kept with a narrow store the tracer does not model.
        (resume(2, of: "diamondBool(Swift.Bool)"), "return ?"),
        (resume(3, of: "diamondBool(Swift.Bool)"), "return ?"),
    ]
    for (name, line) in expected {
        for text in try views(name) { #expect(text.contains(line + "\n"), Comment(rawValue: text)) }
    }
}

/// The store on its own: the callee's context, alone or beside values that
/// mean the same in every funclet, into a fixed slot of the own context.
@Test func onlyAStoreOfTheCalleeContextIntoTheOwnContextIsASpill() {
    func write(kind: String = "context", base: AbstractValue = .asyncContext, indexRegister: String? = nil,
               indexed: Bool = false, _ values: [AbstractValue]) -> MemoryWrite {
        MemoryWrite(kind: kind, base: base, baseRegister: "x20", valueRegisters: values.map { _ in nil }, displacement: 0x10,
                    indexRegister: indexRegister, index: .unknown, indexShift: 0, indexed: indexed, bytes: 8 * values.count,
                    values: values)
    }
    func isSpill(_ write: MemoryWrite) -> Bool {
        Disassembler.isCalleeContextSpill(write) { value in
            switch value {
            case .awaitResult, .argument, .immediate: return true
            default: return false
            }
        }
    }
    #expect(isSpill(write([.asyncCalleeContext, .awaitResult(1)])))
    #expect(isSpill(write([.asyncCalleeContext])))
    // No callee context stored.
    #expect(!isSpill(write([.awaitResult(1), .argument(0)])))
    // This context itself, or an unknown, beside it.
    #expect(!isSpill(write([.asyncCalleeContext, .asyncContext])))
    #expect(!isSpill(write([.asyncCalleeContext, .unknown])))
    // Through another base, or not a context store at all.
    #expect(!isSpill(write(base: .asyncCalleeContext, [.asyncCalleeContext])))
    #expect(!isSpill(write(base: .unknown, [.asyncCalleeContext])))
    #expect(!isSpill(write(kind: "address", [.asyncCalleeContext])))
    // Indexed either way.
    #expect(!isSpill(write(indexRegister: "x8", [.asyncCalleeContext])))
    #expect(!isSpill(write(indexed: true, [.asyncCalleeContext])))
}
