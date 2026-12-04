import Foundation
import Testing
@testable import SwiftDecompilerCore

private func typedAwaitEdgeImage(_ level: String) -> String { "Fixtures/Sample/libTypedAwaitEdge.\(level).dylib" }

/// The shape on its own: a 64-bit `cbz`/`cbnz` of x20 closing the straight
/// line from the first instruction. The thrown outcome leaves by the
/// target of a `cbnz` and by the fallthrough of a `cbz`.
@Test func anAwaitOutcomeBranchIsTheOpeningTestOfX20() throws {
    let engine = try #require(CapstoneEngine())
    func outcome(_ words: [UInt32]) -> (branch: UInt64, thrown: UInt64)? {
        let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
        return ValueTracer.awaitOutcomeBranch(in: engine.disassemble(Data(bytes), address: 0x1000).map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        })
    }
    let nop: UInt32 = 0xd503_201f
    let movX19X0: UInt32 = 0xaa00_03f3   // mov x19, x0
    let bl: UInt32 = 0x9400_0040         // bl +0x100
    let cbzX20: UInt32 = 0xb400_0054     // cbz x20, +8
    let cbnzX20: UInt32 = 0xb500_0054    // cbnz x20, +8
    let ret: UInt32 = 0xd65f_03c0

    let zero = try #require(outcome([movX19X0, bl, cbzX20, nop, ret]))
    #expect(zero.branch == 0x1008)
    #expect(zero.thrown == 0x100c)
    let nonzero = try #require(outcome([movX19X0, cbnzX20, nop, ret]))
    #expect(nonzero.branch == 0x1004)
    #expect(nonzero.thrown == 0x100c)

    // The low half of x20, another register, and a branch to the next
    // instruction separate nothing.
    #expect(outcome([0x3400_0054, nop, ret]) == nil)   // cbz w20, +8
    #expect(outcome([0xb400_0055, nop, ret]) == nil)   // cbz x21, +8
    #expect(outcome([0xb400_0034, nop, ret]) == nil)   // cbz x20, +4
    // x20 written before the test is no longer the flag.
    #expect(outcome([0xaa01_03f4, cbzX20, nop, ret]) == nil)   // mov x20, x1
    // Another branch first, or none at all.
    #expect(outcome([0x5400_0040, cbzX20, nop, ret]) == nil)   // b.eq +8
    #expect(outcome([nop, ret]) == nil)
    // A bit test of x20 is not the zero test, and the first instruction
    // is no exception to the straight line.
    #expect(outcome([0xb6f8_0054, nop, ret]) == nil)   // tbz x20, #63, +8
    #expect(outcome([nop, cbzX20, 0x17ff_fffe, ret]) == nil)   // b -8, to the first instruction
    // A branch of the funclet lands in the line: it is not straight.
    #expect(outcome([nop, nop, cbzX20, 0x17ff_fffe, ret]) == nil)   // b -8
    #expect(outcome([]) == nil)
}

/// An entry that suspends into 0x3000 awaiting `callee`, and the funclet
/// at 0x3000 with the given body.
private func awaitReturnFunclet(_ callee: String, _ words: [UInt32]) throws -> (DisassembledFunction, AsyncFuncletIndex) {
    let engine = try #require(CapstoneEngine())
    func decode(_ words: [UInt32], at start: UInt64, call: String? = nil) -> [Instruction] {
        let bytes = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
        return engine.disassemble(bytes, address: start).map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.controlFlow == .call ? nil : $0.branchTarget, detail: $0.detail,
                        callee: .kept($0.controlFlow == .call ? call : nil))
        }
    }
    // bl swift_task_alloc; adr x9, 0x3000; str x9, [x0, #8]; mov x22, x0; b 0x4000
    let delta = UInt32(0x3000 - 0x1004)
    let adr = 0x1000_0009 | ((delta & 3) << 29) | ((delta >> 2) << 5)
    let entry = decode([0x9400_0000, adr, 0xf900_0409, 0xaa00_03f6, 0x1400_0000 | UInt32((0x4000 - 0x1010) >> 2)],
                       at: 0x1000, call: "swift_task_alloc")
    let index = AsyncFuncletIndex.build(
        hints: .init(entries: [0x1000], awaitReturns: [0x3000]), functionStarts: [0x1000, 0x3000],
        instructions: { $0 == 0x1000 ? entry : [] }, nameOf: { $0 == 0x4000 ? callee : nil })
    let info = try #require(index.info(for: 0x3000, parentName: { _ in "Calls.owner() async -> ()" }))
    let raw = DisassembledFunction(symbol: "resume", demangledName: nil, startAddress: 0x3000,
                                   instructions: decode(words, at: 0x3000), source: .address)
    return (raw.attachingAsyncFunclet(info), index)
}

/// The seed on its own: x0 is the awaited result and x20 the flag only
/// for a typed-throwing callee whose result and error are each one
/// integer register, and only in a funclet that opens on the test.
@Test func theAwaitedResultOfATypedThrowIsSeededOnlyBehindTheOutcomeTest() throws {
    let tested: [UInt32] = [0xaa00_03f3, 0xb400_0054, 0xd503_201f, 0xd65f_03c0]   // mov x19, x0; cbz x20, +8; nop; ret
    let untested: [UInt32] = [0xaa00_03f3, 0xd503_201f, 0xd65f_03c0]
    func map(_ name: String, _ fields: [(Int, Int, String, String)]) -> FieldMap {
        var map = FieldMap(
            typeName: name, instanceSize: fields.map { $0.0 + $0.1 }.max() ?? 0,
            fields: fields.map { (offset: $0.0, bytes: $0.1, name: $0.2, typeEncoding: "") }
        ).withFieldTypeNames(Dictionary(uniqueKeysWithValues: fields.map { ($0.2, $0.3) }))
        map.isStruct = true
        return map
    }
    let maps = [
        "Calls.Code": map("Calls.Code", [(0, 8, "raw", "Swift.Int")]),
        "Calls.Ratio": map("Calls.Ratio", [(0, 8, "r", "Swift.Double")]),
        "Calls.Wide": map("Calls.Wide", [(0, 8, "a", "Swift.Int"), (8, 8, "b", "Swift.Int")]),
    ]
    func seeds(_ callee: String, _ words: [UInt32]) throws -> [String: AbstractValue] {
        let (function, index) = try awaitReturnFunclet(callee, words)
        guard case .asyncFunclet(_, let seeds)? = Disassembler.asyncConvention(
            for: function, base: nil, index: index, fieldMaps: maps)
        else { Issue.record("no convention for \(callee)"); return [:] }
        return seeds
    }
    let typed = "Calls.produce() async throws(Calls.Code) -> Swift.Int"
    let placed = try seeds(typed, tested)
    #expect(placed["x0"] == .awaitResult(1))
    #expect(placed["x20"] == .awaitThrew(1))
    // Nothing separates the outcomes: x0 is either one.
    let merged = try seeds(typed, untested)
    #expect(merged["x0"] == nil)
    #expect(merged["x20"] == nil)
    for callee in [
        // The error is in d0, the result is in d0, the error is two words,
        // the error's layout is not in the image.
        "Calls.produce() async throws(Calls.Ratio) -> Swift.Int",
        "Calls.produce() async throws(Calls.Code) -> Swift.Double",
        "Calls.produce() async throws(Calls.Wide) -> Swift.Int",
        "Calls.produce() async throws(Calls.Other) -> Swift.Int",
        // A closure's name is its source type, not its convention.
        "closure #1 () async throws(Calls.Code) -> Swift.Int in Calls.owner() async -> ()",
    ] {
        let declined = try seeds(callee, tested)
        #expect(declined["x0"] == nil, "\(callee)")
        #expect(declined["x20"] == nil, "\(callee)")
    }
    // An untyped throw keeps its own seeds: the error is x20 itself.
    let untyped = try seeds("Calls.produce() async throws -> Swift.Int", tested)
    #expect(untyped["x0"] == .awaitResult(1))
    #expect(untyped["x20"] == .awaitError(1))
}

/// typedawaitedge.swift, -Onone and -O: the awaited Int is named where
/// the callee returned and nowhere on the thrown edge, where x0 is the
/// error's word. Seeded on both edges the catch read
/// `onError((awaited1 + 1000))`.
@Test func aTypedThrowsAwaitNamesItsResultOnTheReturnEdgeOnlyIfPresent() async throws {
    for level in ["Onone", "O"] {
        let path = typedAwaitEdgeImage(level)
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let functions = try await withStableDependencies {
            try await Disassembler().disassemble(path: path, functionFilter: "TypedAwaitEdge.useCode")
        }
        let entry = try #require(functions.first { $0.asyncFunclet?.isEntry == true })
        let resume = try #require(functions.first { $0.asyncFunclet?.kind == .awaitReturn })
        #expect(entry.renderStructured().contains("let awaited1 = await TypedAwaitEdge.codeAsync("),
                Comment(rawValue: entry.renderStructured()))
        for text in [resume.renderStructured(), resume.renderPseudo()] {
            #expect(text.contains("TypedAwaitEdge.onValue(awaited1)"), Comment(rawValue: "\(level)\n\(text)"))
            #expect(text.contains("TypedAwaitEdge.onError(?)"), Comment(rawValue: "\(level)\n\(text)"))
            #expect(!text.contains("x20"), Comment(rawValue: "\(level)\n\(text)"))
        }
        let structured = resume.renderStructured()
        #expect(structured.contains(level == "O" ? "if (error == nil) {" : "if (error != nil) {"),
                Comment(rawValue: structured))
    }
}

/// The controls in the same image. A two-word error is not in x0 alone
/// and a Double result is in d0: neither await is bound. An untyped
/// throw keeps the binding it had, with its error in x20.
@Test func aWideErrorOrAFloatingResultBindsNoAwaitIfPresent() async throws {
    for level in ["Onone", "O"] {
        let path = typedAwaitEdgeImage(level)
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func text(_ name: String) -> String {
            functions.filter { $0.displayName.contains("TypedAwaitEdge.\(name)(") && $0.asyncFunclet != nil }
                .map { $0.renderStructured() }.joined(separator: "\n")
        }
        for (name, callee) in [("useWide", "wideAsync"), ("useReal", "realAsync")] {
            let body = text(name)
            #expect(body.contains("    await TypedAwaitEdge.\(callee)(?)"), Comment(rawValue: "\(level)\n\(body)"))
            #expect(!body.contains("awaited"), Comment(rawValue: "\(level)\n\(body)"))
        }
        let untyped = text("useAny")
        #expect(untyped.contains("let awaited1 = await TypedAwaitEdge.anyAsync("), Comment(rawValue: untyped))
        #expect(untyped.contains("TypedAwaitEdge.onValue(awaited1)"), Comment(rawValue: untyped))
        #expect(untyped.contains("TypedAwaitEdge.onError(3000)"), Comment(rawValue: untyped))
        #expect(untyped.contains("swift_errorRelease(error)"), Comment(rawValue: untyped))
    }
}

/// -Osize outlines the suspension, and the parent is not recovered: no
/// funclet of the image names an awaited value on any edge.
@Test func anUnrecoveredParentNamesNoAwaitedValueIfPresent() async throws {
    let path = typedAwaitEdgeImage("Osize")
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let text = functions.filter { $0.displayName.contains("TypedAwaitEdge.use") }
        .map { $0.renderStructured() }.joined(separator: "\n")
    #expect(text.contains("TypedAwaitEdge.onError(?)"), Comment(rawValue: text))
    #expect(!text.contains("awaited"), Comment(rawValue: text))
}
