import Foundation
import Testing
@testable import SwiftDecompilerCore
import Ccapstone

private let copyResultImage = "Fixtures/Sample/libCopyResult.Onone.dylib"

/// copyresult.swift at -Onone. `duplicate<T>(_:) -> T` fills its result
/// buffer with one `initializeWithCopy` through T's own witness table
/// (`ldur x8, [x2, #-8]; ldr x8, [x8, #0x10]; blr x8` with x0 the result
/// pointer), so the buffer is the result at the `ret`. `box` copies into
/// one field of a `Box<T>`: the witness is not for the result type and
/// the return stays declined.
@Test func aResultFilledByItsOwnCopyWitnessIsReturnedIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: copyResultImage) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: copyResultImage) }
    func function(_ name: String) throws -> DisassembledFunction {
        try #require(functions.first { $0.displayName == name }, "no \(name)")
    }
    let duplicate = try function("CopyResult.duplicate<A>(A) -> A")
    for text in [duplicate.renderStructured(), duplicate.renderPseudo()] {
        #expect(text.contains("initializeWithCopy value witness for A(&result, arg0)"), Comment(rawValue: text))
        #expect(text.contains("return result") && !text.contains("return ?"), Comment(rawValue: text))
    }
    let box = try function("CopyResult.box<A>(A) -> CopyResult.Box<A>").renderStructured()
    #expect(box.contains("return ?") && !box.contains("return result"), Comment(rawValue: box))
    let one = try function("CopyResult.one<A>(A) -> CopyResult.One<A>").renderStructured()
    #expect(one.contains("return ?") && !one.contains("return result"), Comment(rawValue: one))
    let round = try function("CopyResult.localRound<A>(A) -> A").renderStructured()
    #expect(!round.contains("return result"), Comment(rawValue: round))
}

private func copyResultExit(_ words: [UInt32]) throws -> (exit: IndirectResultExit?, x0: AbstractValue?) {
    let engine = try #require(CapstoneEngine())
    let bytes = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(bytes, address: 0x1000)
    try #require(decoded.count == words.count)
    let body = DisassembledFunction(symbol: "probe", demangledName: nil, startAddress: 0x1000,
        instructions: decoded.map { Instruction(address: $0.address, text: $0.text,
            controlFlow: $0.controlFlow, branchTarget: $0.branchTarget, detail: $0.detail) }, source: .address)
    let result = ValueTracer(entryHasResultBuffer: true).analyze(
        body, entry: .swiftFunction(scalarArguments: ["x0": 0], genericMetadata: ["x1": "A"]))
    let ret = try #require(body.instructions.last).address
    return (result.exitIndirectResults[ret], result.exitValues[ret])
}

/// The tracer's proof, one link missing at a time. x0 is `arg0`, x1 the
/// metadata of `A`, x8 the result pointer.
@Test func aCopyWitnessFillsTheResultOnlyThroughItsOwnTypeIntoTheWholeEmptyBuffer() throws {
    // ldur x9,[x1,#-8]; ldr x9,[x9,#0x10]; mov x2,x1; mov x1,x0; mov x0,x8; blr x9; ret
    let base = try copyResultExit([0xf85f8029, 0xf9400929, 0xaa0103e2, 0xaa0003e1, 0xaa0803e0, 0xd63f0120, 0xd65f03c0])
    #expect(base.exit?.copyInitialized == 0x1014)
    #expect(base.exit?.poisoned == false && base.exit?.whole == nil && base.exit?.stores.isEmpty == true)
    let declined: [(String, [UInt32])] = [
        ("x2 is the argument, not the metadata the witness came from",
         [0xf85f8029, 0xf9400929, 0xaa0003e2, 0xaa0003e1, 0xaa0803e0, 0xd63f0120, 0xd65f03c0]),
        ("the buffer already holds a store: str xzr,[x8]",
         [0xf900011f, 0xf85f8029, 0xf9400929, 0xaa0103e2, 0xaa0003e1, 0xaa0803e0, 0xd63f0120, 0xd65f03c0]),
        ("the destination is a field: add x0,x8,#8",
         [0xf85f8029, 0xf9400929, 0xaa0103e2, 0xaa0003e1, 0x91002100, 0xd63f0120, 0xd65f03c0]),
        ("the source is the result pointer too",
         [0xf85f8029, 0xf9400929, 0xaa0103e2, 0xaa0803e1, 0xaa0803e0, 0xd63f0120, 0xd65f03c0]),
        ("the table is loaded from the argument, no generic metadata",
         [0xf85f8009, 0xf9400929, 0xaa0003e2, 0xaa0003e1, 0xaa0803e0, 0xd63f0120, 0xd65f03c0]),
    ]
    for (what, words) in declined {
        let exit = try copyResultExit(words).exit
        #expect(exit?.copyInitialized == nil, Comment(rawValue: what))
    }
    // mov x19,x8 first and str xzr,[x19] after the copy: the buffer was
    // written again, so it is no longer the copy alone.
    let after = try copyResultExit(
        [0xaa0803f3, 0xf85f8029, 0xf9400929, 0xaa0103e2, 0xaa0003e1, 0xaa0803e0, 0xd63f0120, 0xf900027f, 0xd65f03c0])
    #expect(after.exit.map { $0.poisoned || $0.copyInitialized == nil } != false)
    // str x0,[sp,#0x10] before and ldr x0,[sp,#0x10] after: the result
    // buffer may be that caller-owned slot, which the copy overwrote.
    let kept = try copyResultExit(
        [0xf9000be0, 0xf85f8029, 0xf9400929, 0xaa0103e2, 0xaa0003e1, 0xaa0803e0, 0xd63f0120, 0xf9400be0, 0xd65f03c0])
    #expect(kept.x0 != .argument(0))
}

/// The witness must be the result type's own.
@Test func onlyTheResultTypesOwnCopyWitnessCoversTheResult() {
    let witness = "initializeWithCopy value witness for A"
    #expect(Disassembler.copyWitnessCoversResult(callee: witness, resultType: "A"))
    #expect(!Disassembler.copyWitnessCoversResult(callee: witness, resultType: "CopyResult.One<A>"))
    #expect(!Disassembler.copyWitnessCoversResult(callee: "initializeWithTake value witness for A", resultType: "A"))
    #expect(!Disassembler.copyWitnessCoversResult(callee: nil, resultType: "A"))
    #expect(!Disassembler.copyWitnessCoversResult(callee: witness, resultType: nil))
}

/// copyresult_other.s: the same body under a name whose result is a
/// `One<A>`. The witness is A's, so the buffer's extent is unproven.
@Test func aCopyWitnessForAnotherTypeLeavesTheReturnDeclinedIfPresent() async throws {
    let path = "Fixtures/Sample/libCopyResultOther.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let one = try #require(functions.first { $0.displayName == "CopyOther.one<A>(A) -> CopyOther.One<A>" })
        .renderStructured()
    #expect(one.contains("initializeWithCopy value witness for A(&result, arg0)"), Comment(rawValue: one))
    #expect(one.contains("return ?") && !one.contains("return result"), Comment(rawValue: one))
}

/// copyresult_escape.s (sprint #134): the copy witness returns its
/// destination, the caller's result buffer. handOn passes that pointer to
/// a call that may write the result, so `return result` is unproven; keep
/// passes nil and still returns the copy.
@Test func aCopyWitnessesReturnedResultPointerEscapesIntoACallIfPresent() async throws {
    let path = "Fixtures/Sample/libCopyResultEscape.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let handOn = try #require(functions.first { $0.displayName == "CopyEscape.handOn<A>(A) -> A" })
        .renderStructured()
    #expect(handOn.contains("CopyEscape.sink(&result)"), Comment(rawValue: handOn))
    #expect(handOn.contains("return ?") && !handOn.contains("return result"), Comment(rawValue: handOn))
    let keep = try #require(functions.first { $0.displayName == "CopyEscape.keep<A>(A) -> A" })
        .renderStructured()
    #expect(keep.contains("return result"), Comment(rawValue: keep))
}
