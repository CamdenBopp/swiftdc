import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Every call is rendered, said to be unresolved, folded into another
/// statement or hidden, and a fold or a hiding names its rule. The audit
/// counts them, so a call with no statement always has a stated reason.
private func call(
    _ callee: String?, _ flow: ControlFlow = .call, target: UInt64? = 0x2000,
    consumed: Bool = false, arguments: [String]? = nil, _ adjust: (inout Instruction.Facts) -> Void = { _ in }
) -> Instruction {
    var facts = Instruction.Facts()
    adjust(&facts)
    return Instruction(address: 0x1000, text: flow == .call ? "bl 0x2000" : "b 0x2000", controlFlow: flow,
                       branchTarget: target, callArguments: arguments, resultConsumed: consumed,
                       callee: .kept(callee), facts: facts)
}

private func disposition(_ insn: Instruction, hideRuntime: Bool = true) -> DisassembledFunction.CallDisposition? {
    DisassembledFunction.callDisposition(of: insn, hideRuntime: hideRuntime)
}

@Test func aCallHasOneDisposition() {
    // A named call with nothing else known is its own statement.
    #expect(disposition(call("work")) == .rendered)
    #expect(disposition(call("work", .branch)) == .rendered)
    // Its result printed at its use.
    #expect(disposition(call("work", consumed: true)) == .folded(.resultConsumed))
    // Bound, it is the `let`.
    #expect(disposition(call("work", consumed: true) { $0.binding = .init(name: "r0", expression: "work()") }) == .rendered)
    // A noted statement stands for it, ahead of a binding.
    #expect(disposition(call("setter") {
        $0.statement = .assignment("self.x = arg0")
        $0.binding = .init(name: "r0", expression: "setter()")
    }) == .folded(.statement))
    // A tail call that is the exit, and one kept before an unproved exit.
    #expect(disposition(call("work", .branch) { $0.exit = .normal("work()") }) == .folded(.exit))
    #expect(disposition(call("work", .branch) {
        $0.exit = .unprovenResult("x0")
        $0.callBeforeReturn = "work()"
    }) == .rendered)
}

@Test func anUnnamedCallIsRenderedOnlyWithAKnownTarget() {
    // A direct call to an unnamed address prints `sub_…`.
    #expect(disposition(call(nil)) == .rendered)
    #expect(disposition(call(nil, target: nil)) == .unresolved)
    #expect(disposition(call(nil, target: nil) { $0.functionValueTarget = "r0" }) == .rendered)
    #expect(disposition(call(nil, target: nil) { $0.virtualCallTarget = "virtual A::f()" }) == .rendered)
    #expect(disposition(call(nil, target: nil) { $0.blockInvokeTarget = "r0" }) == .rendered)
    #expect(disposition(call(nil, target: nil) { $0.coroutineResume = "ramp" }) == .rendered)
    #expect(disposition(call(nil, target: nil) { $0.coroutineCompletion = "ramp" }) == .rendered)
    // A branch through a register: a jump when its target is known.
    #expect(disposition(call(nil, .branch, target: nil) { $0.indirectJumpTarget = "x8" }) == .rendered)
    #expect(disposition(call(nil, .branch, target: nil) { $0.indirectJumpTarget = "?" }) == .unresolved)
    #expect(disposition(call(nil, .branch, target: nil) {
        $0.indirectJumpTarget = "?"
        $0.awaitBinding = ""
    }) == .rendered)
    // A branch inside the function, a return and a trap are no calls.
    #expect(disposition(call(nil, .branch, target: 0x1040)) == nil)
    #expect(disposition(Instruction(address: 0x1000, text: "ret", controlFlow: .return)) == nil)
    #expect(disposition(Instruction(address: 0x1000, text: "brk #0x1", controlFlow: .call, callee: .kept("x"))) == nil)
    #expect(disposition(Instruction(address: 0x1000, text: "add x0, x0, #1")) == nil)
}

@Test func aHiddenCallNamesItsRule() {
    func runtime(_ name: String, trusted: Bool = true) -> Instruction {
        call(name) {
            $0.arcIdentityContract = trusted
            $0.namedABIContract = trusted
        }
    }
    #expect(disposition(runtime("swift_retain")) == .hidden(.referenceCount))
    #expect(disposition(runtime("swift_release_n")) == .hidden(.referenceCount))
    #expect(disposition(runtime("swift_bridgeObjectRelease")) == .hidden(.referenceCount))
    #expect(disposition(runtime("objc_release_x19")) == .hidden(.referenceCount))
    #expect(disposition(runtime("objc_retainAutoreleasedReturnValue")) == .hidden(.autorelease))
    #expect(disposition(runtime("objc_autoreleaseReturnValue")) == .hidden(.autorelease))
    #expect(disposition(runtime("swift_beginAccess")) == .hidden(.exclusivity))
    #expect(disposition(runtime("swift_endAccess")) == .hidden(.exclusivity))
    #expect(disposition(runtime("swift_isUniquelyReferenced_nonNull_native")) == .hidden(.uniquenessCheck))
    #expect(disposition(runtime("swift_task_alloc")) == .hidden(.taskAllocation))
    #expect(disposition(runtime("swift_task_dealloc")) == .hidden(.taskAllocation))
    #expect(disposition(runtime("__chkstk_darwin")) == .hidden(.stackProbe))
    // The name alone hides nothing: an in-image function called
    // `swift_retain` is the program's.
    #expect(disposition(runtime("swift_retain", trusted: false)) == .rendered)
    // A pool's scope and a block's heap copy are statements.
    #expect(disposition(runtime("objc_autoreleasePoolPush")) == .rendered)
    #expect(disposition(runtime("objc_retainBlock")) == .rendered)
    // A release that can run a deinit stays.
    #expect(disposition(call("swift_release") {
        $0.arcIdentityContract = true
        $0.releasesStackObject = true
    }) == .rendered)
    #expect(disposition(call("type metadata accessor for Swift.Int")) == .hidden(.genericPlumbing))
    // An array literal's allocation prints `[…]` even where its name is
    // an outlined copy, which is plumbing by its prefix.
    let literal = call("outlined copy of Swift._allocateUninitializedArray<A>(Builtin.Word) -> ([A], Builtin.RawPointer)")
    #expect(disposition(literal) == .rendered)
    #expect(DisassembledFunction.pseudoStatement(of: literal, hideRuntime: true) == "[…]")
    // A cast is in neither hidden list.
    let cast = call("swift_dynamicCastClass", arguments: ["arg0", "type metadata for Demo.Shape"]) {
        $0.namedABIContract = true
    }
    #expect(disposition(cast) == .rendered)
    #expect(DisassembledFunction.pseudoStatement(of: cast, hideRuntime: true) != nil)
    // With runtime calls shown, nothing is hidden, and a consumed result
    // is still printed at its use.
    #expect(disposition(runtime("swift_retain"), hideRuntime: false) == .rendered)
    #expect(disposition(call("type metadata accessor for Swift.Int"), hideRuntime: false) == .rendered)
    #expect(disposition(call("work", consumed: true), hideRuntime: false) == .folded(.resultConsumed))
}

/// The disposition is a second reading of what `pseudoStatement` does.
/// On every instruction of every fixture the two agree: a call has a
/// statement exactly when it is rendered, unresolved, or folded into the
/// statement noted at it.
@Test func dispositionsAgreeWithTheStatementsOnTheFixturesIfPresent() async throws {
    let directory = "Fixtures/Sample"
    let images = ((try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? [])
        .filter { $0.hasSuffix(".dylib") }.sorted()
        // Every sixth image, by name: the whole corpus takes four minutes
        // and says nothing more. The list below fails if the sample stops
        // covering a disposition.
        .enumerated().filter { $0.offset % 6 == 0 }.map(\.element)
    guard !images.isEmpty else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "no fixtures built")
        return
    }
    var calls = 0, seen = Set<String>()
    for image in images {
        let functions = try await withStableDependencies {
            try await Disassembler(preset: .default).disassemble(path: "\(directory)/\(image)")
        }
        for function in functions {
            for insn in function.instructions where !insn.thenThrows {
                for hideRuntime in [true, false] {
                    let statement = DisassembledFunction.pseudoStatement(of: insn, hideRuntime: hideRuntime)
                    guard let disposition = DisassembledFunction.callDisposition(of: insn, hideRuntime: hideRuntime) else {
                        // No call boundary: a `bl` is always one.
                        #expect(insn.controlFlow != .call || insn.isTrap,
                                "\(image) \(function.symbol) 0x\(String(insn.address, radix: 16))")
                        continue
                    }
                    let shown: Bool = switch disposition {
                    case .rendered, .unresolved, .folded(.exit), .folded(.statement): true
                    case .folded(.resultConsumed), .hidden: false
                    }
                    #expect(shown == (statement != nil), """
                        \(image) \(function.symbol) 0x\(String(insn.address, radix: 16)) \(insn.text): \
                        \(disposition) but statement \(statement ?? "nil")
                        """)
                    if hideRuntime {
                        calls += 1
                        seen.insert(disposition.label + (disposition.rule.map { " \($0)" } ?? ""))
                    }
                }
            }
        }
    }
    #expect(calls > 5_000, "\(calls) calls checked")
    // The corpus exercises every disposition the audit counts.
    for expected in ["rendered", "unresolved", "folded exit", "folded statement", "folded result-consumed",
                     "hidden reference-count", "hidden autorelease", "hidden exclusivity", "hidden uniqueness-check",
                     "hidden task-allocation", "hidden stack-probe", "hidden generic-plumbing"] {
        #expect(seen.contains(expected), "no \(expected) call in the fixtures")
    }
}

/// The flat render records one event for each call boundary, and only
/// while a probe listens.
@Test func theFlatViewRecordsEachCallsDispositionIfPresent() async throws {
    // C calls, all rendered, and a Swift image whose calls are hidden and
    // folded too.
    let paths = ["Fixtures/Sample/libEscapedStore.dylib", "Fixtures/Sample/libSample.dylib"]
    guard paths.allSatisfy(FileManager.default.fileExists(atPath:)) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(paths)")
        return
    }
    for path in paths { try await checkRecordedDispositions(path) }
}

private func checkRecordedDispositions(_ path: String) async throws {
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let recorder = ProbeRecorder(filter: ProbeFilter(events: [ProbeEvent.renderedCall.id]))
    let rendered = Probe.recording(recorder) { functions.map { $0.renderPseudo() } }
    #expect(rendered == functions.map { $0.renderPseudo() })
    var recorded: [UInt64: String] = [:]
    for record in recorder.records {
        let address = try #require(record.address)
        var text = ""
        for field in record.fields {
            if case .label(let label) = field.value { text += text.isEmpty ? label : " \(label)" }
        }
        #expect(recorded[address] == nil, "two events at 0x\(String(address, radix: 16))")
        recorded[address] = text
    }
    var expected: [UInt64: String] = [:]
    for function in functions {
        for insn in function.instructions {
            guard let disposition = DisassembledFunction.callDisposition(of: insn) else { continue }
            expected[insn.address] = disposition.label + (disposition.rule.map { " \($0)" } ?? "")
        }
    }
    #expect(recorded == expected, "\(path)")
    if path.hasSuffix("libEscapedStore.dylib") {
        #expect(expected.count == 8, "\(expected)")
    } else {
        #expect(expected.values.contains { $0.hasPrefix("hidden ") }, "\(path) hides no call")
        #expect(expected.values.contains { $0.hasPrefix("folded ") }, "\(path) folds no call")
    }
}
