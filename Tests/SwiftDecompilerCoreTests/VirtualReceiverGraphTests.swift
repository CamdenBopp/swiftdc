import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A call through a vtable slot of a receiver that is not self carried the
/// declared implementation's address as its target. `xrefs -f
/// VirtualReceiver.Animal.sound` listed `onParameter` as a caller (a Dog
/// passed to it never reaches Animal.sound), the footer's count of sites
/// that dispatch indirectly left the `blr` out, and the JSON gave a `blr
/// x8` a `branchTarget`.

private func virtualSite() -> DisassembledFunction {
    var facts = Instruction.Facts()
    facts.isVirtualDispatch = true
    return DisassembledFunction(
        symbol: "f", demangledName: nil, startAddress: 0x1000,
        instructions: [
            Instruction(address: 0x1000, text: "blr x8", annotation: "→ M.Base.v() -> Swift.Int", controlFlow: .call,
                        branchTarget: 0x2000, facts: facts),
            Instruction(address: 0x1004, text: "bl 0x2000", annotation: "→ M.Base.v() -> Swift.Int", controlFlow: .call,
                        branchTarget: 0x2000),
            Instruction(address: 0x1008, text: "ret", controlFlow: .return),
        ],
        source: .symbol)
}

private func baseBody() -> DisassembledFunction {
    DisassembledFunction(
        symbol: "v", demangledName: "M.Base.v() -> Swift.Int", startAddress: 0x2000,
        instructions: [Instruction(address: 0x2000, text: "ret", controlFlow: .return)], source: .symbol)
}

@Test func aVirtualCallIsNoEdgeAndCountsAsUnresolved() {
    let functions = [virtualSite(), baseBody()]
    // Whole, and slimmed to its sites as a streamed graph holds it.
    for graph in [CallGraph(functions: functions), CallGraph(functions: functions.map(CallGraph.sites(of:)))] {
        // The `bl` is the one caller; the `blr` through the slot is none.
        #expect(graph.callers(of: 0x2000).map(\.site) == [0x1004])
        #expect(graph.unresolvedCallSites == 1)
        #expect(graph.externalCallSites == 0)
    }
}

@Test func aVirtualCallHasNoBranchTargetInJSON() throws {
    let document = try jsonPayload([virtualSite()].jsonString(), "functions", schema: .disasm)
    let instructions = try #require(document.first?["instructions"] as? [[String: Any]])
    let slot = try #require(instructions.first { $0["address"] as? String == "0x1000" })
    #expect(slot["branchTarget"] == nil)
    #expect(slot["callee"] as? String == "M.Base.v() -> Swift.Int")
    #expect(slot["annotation"] as? String == "→ virtual M.Base.v() -> Swift.Int")
    let direct = try #require(instructions.first { $0["address"] as? String == "0x1004" })
    #expect(direct["branchTarget"] as? String == "0x2000")
}

@Test func aSlotCallIsNoCallerOfTheDeclaredImplementationIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libVirtualReceiver.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        let calls = functions.flatMap(\.instructions).filter { $0.controlFlow == .call }
        let virtual = calls.filter(\.facts.isVirtualDispatch)
        #expect(virtual.count == ["Onone": 8, "O": 6, "Osize": 4][level], "\(path)")
        // Every other call with no target and no import's name: 1, 2 and 1
        // before the fix, the whole of the footer's count.
        let unnamed = calls.filter { !$0.facts.isVirtualDispatch && $0.branchTarget == nil
            && ($0.callee == nil || $0.facts.isWitnessDispatch) }
        #expect(unnamed.count == ["Onone": 1, "O": 2, "Osize": 1][level], "\(path)")
        let sound = try #require(
            functions.first { $0.demangledName == "VirtualReceiver.Animal.sound() -> Swift.Int" }, "\(path)")
        for graph in [CallGraph(functions: functions), CallGraph(functions: functions.map(CallGraph.sites(of:)))] {
            let sites = Set(virtual.map(\.address))
            #expect(graph.edges.allSatisfy { !sites.contains($0.site) }, "\(path)")
            #expect(graph.unresolvedCallSites == unnamed.count + virtual.count, "\(path)")
            // `super.sound()` in Dog.parent is the only call to the body,
            // and only -Onone keeps it: -O and -Osize inline it.
            let callers = graph.callers(of: sound.startAddress)
            #expect(callers.count == (level == "Onone" ? 1 : 0), "\(path): \(callers.map(\.site))")
        }
    }
}
