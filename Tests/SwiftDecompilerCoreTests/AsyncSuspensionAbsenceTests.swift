import Foundation
import Testing
@testable import SwiftDecompilerCore

private let absenceClaim = "// async function: no suspension point"
private let absenceUnknown = "// async function: suspension points, if any, were not recovered"

private func absenceInstructions(_ words: [UInt32], at address: UInt64 = 0x1000) throws -> [Instruction] {
    let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
    let engine = try #require(CapstoneEngine())
    let decoded = engine.disassemble(Data(bytes), address: address)
    try #require(decoded.count == words.count)
    return decoded.map(Disassembler.instruction(decoded:))
}

private func absenceFunction(_ words: [UInt32], helper: [UInt32]? = nil,
                             boundCall: Bool = true) throws -> DisassembledFunction {
    let instructions = try absenceInstructions(words)
    var bodies = [UInt64(0x1000): instructions]
    if let helper { bodies[0x2000] = try absenceInstructions(helper, at: 0x2000) }
    var hints = AsyncFuncletIndex.HintSections()
    hints.entries = [0x1000]
    let index = AsyncFuncletIndex.build(hints: hints, functionStarts: Set(bodies.keys),
        instructions: { bodies[$0] ?? [] }, nameOf: { address in
            if address == 0x1000 { return "Absence.entry() async -> Swift.Int" }
            if address == 0x2000 { return "OUTLINED_FUNCTION_0" }
            return address == 0x3000 && boundCall ? "sync_bound_call" : nil
        })
    let info = try #require(index.info(for: 0x1000, parentName: { _ in "Absence.entry" }))
    return DisassembledFunction(symbol: "_absence", demangledName: "Absence.entry() async -> Swift.Int",
        startAddress: 0x1000, instructions: instructions, source: .symbol).attachingAsyncFunclet(info)
}

@Test func noRecoveredResumeIsNotProofOfNoSuspension() throws {
    let info = AsyncFuncletInfo(parent: 0x1000, parentName: "entry", ordinal: 0, kind: nil,
        predecessor: nil, chain: [0x1000])
    let function = DisassembledFunction(symbol: "_manual", demangledName: nil, startAddress: 0x1000,
        instructions: [], source: .symbol).attachingAsyncFunclet(info)
    #expect(function.asyncHeaderLine() == absenceUnknown)
    #expect(function.renderPseudo().contains(absenceUnknown))
    #expect(function.renderStructured().contains(absenceUnknown))
    #expect(function.render().contains(absenceUnknown))
}

@Test func resumeParentOnlyBodiesKeepTheAbsenceClaim() throws {
    let positive: [[UInt32]] = [
        [0xf94006c1,0xd61f0020], // ldr x1,[x22,#8]; br x1
        [0xf94006c1,0x91000400,0xd61f0020], // result calculation between load/return
        [0xf94006c1,0xb4000055,0xaa1503f4,0xd61f0020], // joined throwing exit
        [0x94000800,0xf94006c1,0xd61f0020], // bound synchronous call before load
        [0xf94006c1,0xd61f0020,0xd503201f], // unreachable alignment padding
        [0xb4000060,0xf94006c1,0xd61f0020,0xf94006c1,0xd61f0020], // two own returns
    ]
    for words in positive { #expect(try absenceFunction(words).asyncHeaderLine() == absenceClaim) }
}

@Test func unsafeAsyncExitProofsRemainUnknown() throws {
    let negative: [[UInt32]] = [
        [0xf94006c1,0x17fffffd], // external direct branch
        [0xf94006c1,0xd63f0120,0xd61f0020], // call within return window
        [0xf9400ac1,0xd61f0020], // wrong header offset
        [0xaa0003f6,0xf94006c1,0xd61f0020], // x22 replaced
        [0xb4000040,0xf94006c1,0xd61f0020], // branch skips load
        [0xf94006c1,0xd65f03c0], // ordinary ret
        [0xf94006c1,0xaa0003e1,0xd61f0020], // target overwritten
        [0xf94006c1,0xd4200020], // trap, not a proved return
        [0xf94006c1,0xd4200020,0xd61f0020], // trap before an apparent return
        [0xf90003f6,0xf94003e0,0xf9000408,0xf94006c1,0xd61f0020], // saved context alias overwrites header
        [0xf90003f6,0x910003e0,0x940007fe,0xf94006c1,0xd61f0020], // stack alias exported to call
        [0xd61f0020], // no definition
        [0x14000000], // no returning path, only a cycle
        [0xf94006c1,0xb4000040,0xd61f0020,0xd503201f], // reachable fallthrough
        [0xd63f0120,0xf94006c1,0xd61f0020], // unresolved call before load
        [0xf90006c0,0xf94006c1,0xd61f0020], // ResumeParent overwritten
        [0xaa1603e0,0xf9000408,0xf94006c1,0xd61f0020], // context alias overwrites header
    ]
    for words in negative { #expect(try absenceFunction(words).asyncHeaderLine() == absenceUnknown, "\(words)") }
    #expect(try absenceFunction([0x94000800,0xf94006c1,0xd61f0020], boundCall: false).asyncHeaderLine() == absenceUnknown)
    #expect(try absenceFunction([0x94000400,0xf94006c1,0xd61f0020],
        helper: [0xaa0003f6,0xd65f03c0]).asyncHeaderLine() == absenceUnknown)
    #expect(try absenceFunction([0x94000400,0xf94006c1,0xd61f0020],
        helper: [0xf90006c0,0xd65f03c0]).asyncHeaderLine() == absenceUnknown)
}

private func absenceImage(_ path: String) async throws -> [DisassembledFunction]? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler().disassemble(path: path) }
}

@Test func unrecoveredOutlinedAndSharedResumesDoNotClaimAbsenceIfPresent() async throws {
    if let functions = try await absenceImage("Fixtures/Sample/libTypedAwaitEdge.Osize.dylib") {
        let entries = functions.filter { $0.asyncFunclet?.isEntry == true }
        #expect(entries.count == 8)
        for entry in entries { #expect(entry.asyncHeaderLine() == absenceUnknown, "\(entry.displayName)") }
    }
    if let functions = try await absenceImage("Fixtures/Sample/libAsyncIsolation.O.concurrent.dylib") {
        for name in ["outer","hiddenCaller","literalCaller","longOuter","boxOuter"] {
            let function = try #require(functions.first { $0.displayName.hasPrefix("AsyncIsolation.\(name)(") })
            #expect(function.asyncHeaderLine() == absenceUnknown, "\(function.displayName)")
        }
    }
}

@Test func provenAsyncLeafHeadersSurviveAndOnoneIsConservativeIfPresent() async throws {
    for (path,prefix) in [
        ("Fixtures/Sample/libAsyncReturn.opt.dylib","AsyncReturn.plusOne("),
        ("Fixtures/Sample/libAsyncReturn.size.dylib","AsyncReturn.plusOne("),
        ("Fixtures/Sample/libAsyncExitShapes.dylib","M.plain("),
        ("Fixtures/Sample/libAsyncCallEffects.dylib","AsyncCalls.branchCallLeaf("),
        ("Fixtures/Sample/libOutlinedFrame.dylib","Test.relay("),
        ("Fixtures/Sample/libIndirectAwait.opt.dylib","IndirectAwait.Base.fetch("),
        ("Fixtures/Sample/libAsyncIsolation.O.concurrent.dylib","AsyncIsolation.constant(")
    ] {
        guard let functions = try await absenceImage(path) else { continue }
        let function = try #require(functions.first { $0.displayName.hasPrefix(prefix) }, "\(path): \(prefix)")
        #expect(function.asyncHeaderLine() == absenceClaim, "\(path): \(function.displayName)")
    }
    if let functions = try await absenceImage("Fixtures/Sample/libAsyncReturn.dylib") {
        let function = try #require(functions.first { $0.displayName.hasPrefix("AsyncReturn.plusOne(") })
        #expect(function.asyncHeaderLine() == absenceUnknown)
    }
    if let functions = try await absenceImage("Fixtures/Sample/libTypedAwaitEdge.O.dylib") {
        let function = try #require(functions.first { $0.displayName.hasPrefix("TypedAwaitEdge.useCode(") })
        #expect(function.asyncHeaderLine()?.contains("1 resume funclet(s)") == true)
    }
}

@Test func asyncAbsenceJSONCarriesOnlyPositiveProof() throws {
    let proven = try absenceFunction([0xf94006c1,0xd61f0020])
    let unknown = try absenceFunction([0xaa0003f6,0xf94006c1,0xd61f0020])
    let values = try #require(JSONSerialization.jsonObject(with: Data([proven,unknown].jsonString().utf8)) as? [[String:Any]])
    let first = try #require(values[0]["async"] as? [String:Any])
    let second = try #require(values[1]["async"] as? [String:Any])
    #expect(first["suspendsNowhere"] as? Bool == true)
    #expect(second["suspendsNowhere"] == nil)
}
