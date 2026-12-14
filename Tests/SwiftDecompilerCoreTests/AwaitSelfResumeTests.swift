import Foundation
import Testing
@testable import SwiftDecompilerCore

/// `bl swift_task_alloc; adr x9, <resume>; str x9, [x0, #8]; mov x22, x0;
/// b 0x4000` at `start`: the handoff of an await that continues at
/// `resume`.
private func handoff(at start: UInt64, resume: UInt64, engine: CapstoneEngine) -> [Instruction] {
    let delta = UInt32(truncatingIfNeeded: Int64(bitPattern: resume) - Int64(bitPattern: start + 4))
    let adr = 0x1000_0009 | ((delta & 3) << 29) | (((delta >> 2) & 0x7ffff) << 5)
    let branch = 0x1400_0000 | (UInt32(truncatingIfNeeded: (0x4000 - Int64(start + 16)) >> 2) & 0x03ff_ffff)
    let words: [UInt32] = [0x9400_0000, adr, 0xf900_0409, 0xaa00_03f6, branch]
    let bytes = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    return engine.disassemble(bytes, address: start).map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.controlFlow == .call ? nil : $0.branchTarget, detail: $0.detail,
                    callee: .kept($0.controlFlow == .call ? "swift_task_alloc" : nil))
    }
}

/// The index on its own. A declared await-return funclet that hands its
/// own start to the callee it awaits is its own continuation, and the
/// handoff is a suspension. Without the hint sections a body that takes
/// its own address proves nothing.
@Test func aDeclaredResumeFuncletCanResumeIntoItself() throws {
    let engine = try #require(CapstoneEngine())
    let entry = handoff(at: 0x1000, resume: 0x3000, engine: engine)
    let resume = handoff(at: 0x3000, resume: 0x3000, engine: engine)
    let hinted = AsyncFuncletIndex.build(
        hints: .init(entries: [0x1000], awaitReturns: [0x3000]), functionStarts: [0x1000, 0x3000],
        instructions: { $0 == 0x1000 ? entry : $0 == 0x3000 ? resume : [] },
        nameOf: { $0 == 0x4000 ? "Calls.g(Swift.Int) async -> Swift.Int" : nil })
    #expect(hinted.suspensions[0x1010]?.resume == 0x3000)
    #expect(hinted.suspensions[0x3010]?.resume == 0x3000)
    #expect(hinted.suspensions[0x3010]?.isExecutorHop == false)
    #expect(hinted.chains[0x1000] == [0x1000, 0x3000])
    #expect(hinted.funclets[0x3000]?.parent == 0x1000)

    // No hints: 0x3000 taking its own address is any self-reference.
    let bare = AsyncFuncletIndex.build(
        hints: nil, functionStarts: [0x1000, 0x3000],
        instructions: { $0 == 0x1000 ? entry : $0 == 0x3000 ? resume : [] },
        nameOf: { $0 == 0x4000 ? "Calls.g(Swift.Int) async -> Swift.Int" : nil })
    #expect(bare.suspensions[0x3010] == nil)
}

/// awaitselfresume.swift at -O: the rotated loop's later laps await from
/// the resume funclet, which printed the await as a plain call,
/// `AwaitSelfResume.g(?)`.
@Test func anAwaitIssuedFromItsOwnResumeFuncletIsAnAwaitIfPresent() async throws {
    let path = "Fixtures/Sample/libAwaitSelfResume.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let resume = try #require(functions.first {
        $0.displayName.contains("AwaitSelfResume.sumLoop(") && $0.asyncFunclet?.kind == .awaitReturn
    })
    for text in [resume.renderStructured(), resume.renderPseudo()] {
        #expect(text.contains("await AwaitSelfResume.g("), Comment(rawValue: text))
        let bare = text.split(separator: "\n").filter {
            $0.contains("AwaitSelfResume.g(") && !$0.contains("await ")
        }
        #expect(bare.isEmpty, Comment(rawValue: text))
    }
    // Two awaits resume here, the entry's and its own.
    #expect(resume.renderStructured().contains("entered when one of several awaits returns"),
            Comment(rawValue: resume.renderStructured()))
    // The control: one await, and its resume funclet awaits nothing.
    let once = functions.filter { $0.displayName.contains("AwaitSelfResume.sumOnce(") }
        .map { $0.renderStructured() }.joined(separator: "\n")
    #expect(once.contains("let awaited1 = await AwaitSelfResume.g("), Comment(rawValue: once))
    #expect(once.components(separatedBy: "AwaitSelfResume.g(").count == 2, Comment(rawValue: once))
}

/// -Onone keeps the loop in separate funclets joined by executor hops:
/// both awaits were already awaits, and stay so.
@Test func anUnrotatedLoopAwaitsInEachFuncletIfPresent() async throws {
    let path = "Fixtures/Sample/libAwaitSelfResume.Onone.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let text = functions.filter { $0.displayName.contains("AwaitSelfResume.sumLoop(") }
        .map { $0.renderStructured() }.joined(separator: "\n")
    #expect(text.components(separatedBy: "await AwaitSelfResume.g(").count == 3, Comment(rawValue: text))
}
