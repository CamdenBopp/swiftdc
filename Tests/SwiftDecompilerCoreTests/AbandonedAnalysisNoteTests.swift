import Foundation
import Testing
@testable import SwiftDecompilerCore

/// F5 of docs/STABLE-1.0.md: a function whose value analysis was given up
/// at one of the tracer's bounds says so in its text. The tracer claims
/// nothing there, which is the rule, but the body then read like any
/// other function the analysis found little in.

private let note = "// value analysis stopped at its %@: values, arguments and conditions here are not recovered"

private func bodies(_ image: String, bounds: (iterationsPerBlock: Int, stateFactBudget: Int)?) async throws
    -> [(function: DisassembledFunction, views: [[String]])]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return nil
    }
    var disassembler = Disassembler()
    disassembler.tracerBounds = bounds
    let functions = try await withStableDependencies { [disassembler] in try await disassembler.disassemble(path: path) }
    return functions.map { function in
        (function, [function.renderPseudo(), function.renderStructured()].map {
            $0.components(separatedBy: "\n").dropFirst().map { $0.trimmingCharacters(in: .whitespaces) }
        })
    }
}

@Test func aFunctionWhoseAnalysisWasAbandonedSaysSoIfPresent() async throws {
    // The tracer's own bounds: nothing in this image reaches them.
    guard let ordinary = try await bodies("libCondTail.dylib", bounds: nil) else { return }
    for (function, views) in ordinary {
        for body in views { #expect(!body.contains { $0.contains("value analysis stopped") }, "\(function.displayName)") }
        #expect(function.instructions.first?.facts.analysisAbandoned == nil)
    }
    #expect(ordinary.contains { $0.views[0].contains { $0.contains("arg0") } })
    // No state budget at all: every function that holds a fact gives up,
    // says so first under its header in both views, and recovers no value.
    let starved = try #require(try await bodies("libCondTail.dylib", bounds: (64, 0)))
    let pick = try #require(starved.first { $0.function.displayName == "_ct_pick" })
    for body in pick.views {
        #expect(body.first == String(format: note, "state budget"), "\(body)")
        #expect(!body.contains { $0.contains("arg0") }, "\(body)")
    }
    #expect(pick.function.instructions.first?.facts.analysisAbandoned == "state budget")
    let document = try jsonPayload([pick.function].jsonString(), "functions", schema: .disasm)
    #expect(document.first?["analysisStoppedAt"] as? String == "state budget")
    let plain = try jsonPayload(ordinary.map(\.function).jsonString(), "functions", schema: .disasm)
    #expect(plain.allSatisfy { $0["analysisStoppedAt"] == nil })
}

@Test func theIterationCapIsNamedAsItselfIfPresent() async throws {
    // No iterations a block: a function of more than the fixed allowance
    // of block visits stops at the cap; a small one finishes.
    guard let capped = try await bodies("libSample.dylib", bounds: (0, 8_000_000)) else { return }
    let stopped = capped.filter { $0.function.instructions.first?.facts.analysisAbandoned != nil }
    #expect(!stopped.isEmpty && stopped.count < capped.count, "\(stopped.count) of \(capped.count)")
    for (function, views) in stopped {
        #expect(function.instructions.first?.facts.analysisAbandoned == "fixpoint cap")
        for body in views { #expect(body.first == String(format: note, "fixpoint cap"), "\(function.displayName): \(body.prefix(2))") }
    }
    for (function, views) in capped where function.instructions.first?.facts.analysisAbandoned == nil {
        for body in views { #expect(!body.contains { $0.contains("value analysis stopped") }, "\(function.displayName)") }
    }
}

/// The tracer says which bound it gave up at, and nothing when it finished.
@Test func theTracerNamesTheBoundItStoppedAt() throws {
    // A loop of two blocks: `1: sub x0, x0, #1; cbnz x0, 1b; ret`.
    let engine = try #require(CapstoneEngine())
    let words: [UInt32] = [0xd1000400, 0xb5ffffe0, 0xd65f03c0]
    let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
    let decoded = engine.disassemble(Data(bytes), address: 0x1000)
    try #require(decoded.count == words.count)
    let function = DisassembledFunction(
        symbol: "_loop", demangledName: nil, startAddress: 0x1000,
        instructions: decoded.map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        },
        source: .address)
    #expect(ValueTracer().analyze(function).abandoned == nil)
    var starved = ValueTracer()
    starved.stateFactBudget = 0
    #expect(starved.analyze(function).abandoned == "state budget")
    #expect(starved.analyze(function).callSites.isEmpty)
}
