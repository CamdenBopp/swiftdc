import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint E10-c. A rethrow has no `swift_willThrow`: the caller tests x21
/// after a throwing call and returns with it as it is. Only a hook, a fresh
/// error box or a nonzero constant proved a throw, so such an exit was
/// `machine_return() /* unresolved Swift success/error exit */`. An exit
/// every path reaches by the nonzero edge of a full-width `cbnz x21`, with
/// x21 unwritten since, is a throw. erroredge.s states each function's
/// true behaviour.
private func body(_ name: String, structured: Bool = true) async throws -> [String]? {
    let path = "Fixtures/Sample/libErrorEdge.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("ErrorEdge.\(name)(") }, "\(name)")
    let text = structured ? function.renderStructured() : function.renderPseudo()
    return text.components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

private let unresolved = DisassembledFunction.unresolvedSwiftExitStatement

@Test func anExitOnlyTheErrorEdgeReachesIsAThrowIfPresent() async throws {
    guard let own = try await body("own") else { return }
    #expect(own == ["let r0 = ErrorEdge.risky(arg0)", "if (error != nil) {", "throw ?", "} else {", "return (r0 + 1)", "}"])
    // After a call that keeps x21, into the epilogue the return shares.
    #expect(try await body("cleanup") == ["let r0 = ErrorEdge.risky(arg0)", "if (error != nil) {", "free(0)", "throw ?", "}", "return (r0 + 1)"])
    // An entry is no error: risky's own normal return stays a return.
    #expect(try #require(try await body("risky")).contains("return (arg0 << 1)"))
}

/// What proves nothing, or something else.
@Test func anErrorEdgeProvesNoThrowPastAWriteOrAnUnknownCallIfPresent() async throws {
    guard let written = try await body("written") else { return }
    #expect(written.contains(unresolved) && !written.contains("throw ?"), "\(written)")
    // x21 cleared: the error is swallowed and the path returns.
    #expect(try await body("zeroed") == ["let r0 = ErrorEdge.risky(arg0)", "if (error != nil) {", "return r0", "} else {", "return (r0 + 1)", "}"])
    for name in ["narrow", "called", "late", "after", "both"] {
        let lines = try #require(try await body(name))
        #expect(lines.contains(unresolved) && !lines.contains("throw ?"), "\(name): \(lines)")
    }
    // An async function's error does not travel in x21.
    let waited = try #require(try await body("waited"))
    #expect(!waited.contains("throw ?"), "\(waited)")
}

/// The error edge of the test itself, into the epilogue the return shares
/// (swiftc's usual layout). The test block also falls through, so the
/// throw is the edge's: `if (error != nil) { throw ? }`, never a throw at
/// the end of the test block, which read as unconditional. The shared
/// exit is then the return of the path that is left.
@Test func theTestsOwnErrorEdgeIsAThrowOnThatEdgeIfPresent() async throws {
    guard let shared = try await body("shared") else { return }
    #expect(shared == ["let r0 = ErrorEdge.risky(arg0)", "if (error != nil) {", "throw ?", "} else {", "return (r0 + 1)", "}"])
    // The flat view has no edge: it lists the throw where the test is.
    #expect(try await body("shared", structured: false) == ["let r0 = ErrorEdge.risky(arg0)", "throw ?", "return (r0 + 1)"])
    // The shared block writes x21: nothing is claimed for either path.
    for structured in [true, false] {
        let late = try #require(try await body("sharedLate", structured: structured))
        #expect(!late.contains("throw ?") && late.contains(unresolved), "\(late)")
    }
}

/// An error edge that leaves a loop: the throw is printed where the test
/// is, inside the loop, and never as a labelled block at an address no
/// instruction has (`loc_…5: throw ?` with a `goto` to it).
@Test func anErrorEdgeOutOfALoopIsPrintedInPlaceIfPresent() async throws {
    guard let looped = try await body("looped") else { return }
    let test = try #require(looped.firstIndex(of: "if (error != nil) {"), "\(looped)")
    #expect(looped[test + 1] == "throw ?", "\(looped)")
    // Every label is an instruction's address.
    for line in looped {
        guard let at = line.range(of: "loc_") else { continue }
        let digits = line[at.upperBound...].prefix { $0.isHexDigit }
        #expect(try #require(UInt64(digits, radix: 16)) % 4 == 0, "\(looped)")
    }
    #expect(looped.filter { $0 == "throw ?" }.count == 1, "\(looped)")
    #expect(looped.contains { $0.hasPrefix("while ") }, "\(looped)")
}

/// The split the structurer works on: the test's error successor becomes a
/// block of its own that only throws.
@Test func anErrorEdgeGetsABlockOfItsOwnIfPresent() async throws {
    let path = "Fixtures/Sample/libErrorEdge.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let shared = try #require(functions.first { $0.displayName.hasPrefix("ErrorEdge.shared(") })
    let test = try #require(shared.instructions.first { $0.facts.errorEdge != nil })
    #expect(test.controlFlow == .conditionalBranch)
    let plain = shared.basicBlocks()
    let split = DisassembledFunction.splittingErrorEdges(plain)
    #expect(split.count == plain.count + 1)
    let sink = try #require(split.first { $0.startAddress == test.address + 1 })
    #expect(sink.successors.isEmpty && sink.instructions.map(\.exit) == [.throw("?")])
    let from = try #require(split.first { $0.instructions.last?.address == test.address })
    let target = try #require(test.facts.errorEdge)
    #expect(from.successors.contains(sink.startAddress) && !from.successors.contains(target))
    // No error edge, no split.
    let own = try #require(functions.first { $0.displayName.hasPrefix("ErrorEdge.own(") })
    #expect(DisassembledFunction.splittingErrorEdges(own.basicBlocks()).count == own.basicBlocks().count)
}

/// Only a conditional branch with two distinct successors has an edge an
/// `if` can print.
@Test func onlyATwoWayConditionalBranchIsATest() {
    func block(_ flow: ControlFlow, _ successors: [UInt64], cases: [UInt64]? = nil) -> BasicBlock {
        BasicBlock(startAddress: 0, instructions: [Instruction(address: 0, text: "x", controlFlow: flow)],
                   successors: successors, switchCases: cases)
    }
    #expect(DisassembledFunction.isTwoWayTest(block(.conditionalBranch, [8, 4])))
    #expect(!DisassembledFunction.isTwoWayTest(block(.conditionalBranch, [4, 4])))
    #expect(!DisassembledFunction.isTwoWayTest(block(.conditionalBranch, [4])))
    #expect(!DisassembledFunction.isTwoWayTest(block(.branch, [8, 4])))
    #expect(!DisassembledFunction.isTwoWayTest(block(.conditionalBranch, [8, 4], cases: [8, 4])))
    #expect(!DisassembledFunction.isTwoWayTest(block(.conditionalBranch, [8, 4, 12])))
    #expect(!DisassembledFunction.isTwoWayTest(block(.conditionalBranch, [8, 4, 4])))
    // A block that is no such test is left whole even with the fact.
    let fact = Instruction(address: 0, text: "x", controlFlow: .branch, facts: Instruction.Facts())
    let whole = BasicBlock(startAddress: 0, instructions: [fact], successors: [8, 4])
    #expect(DisassembledFunction.splittingErrorEdges([whole]).count == 1)
}

/// Sprint E01-a. On the path where the test found no error, swiftc parks
/// x21 in a callee-saved register around a call and puts it back. The
/// zero travels with the value, so the exit after the restore is still a
/// proven return: it was `machine_return() /* unresolved … */`.
@Test func aParkedErrorRegisterIsStillZeroWhenRestoredIfPresent() async throws {
    guard let parked = try await body("parked") else { return }
    #expect(parked == ["let r0 = ErrorEdge.risky(arg0)", "if (error != nil) {", "throw ?", "} else {",
                       "free(0)", "return (r0 + 1)", "}"])
    // Half a register, a copy written between, and a copy a call does not
    // keep prove nothing: the throw edge stands, the return does not.
    for name in ["parkedNarrow", "parkedLost", "parkedScratch"] {
        let lines = try #require(try await body(name))
        #expect(lines.contains(unresolved) && !lines.contains { $0.hasPrefix("return ") }, "\(name): \(lines)")
        #expect(lines.contains("throw ?"), "\(name): \(lines)")
    }
}

@Test func onlyAWholeRegisterMoveCarriesTheFact() throws {
    let engine = try #require(CapstoneEngine())
    func move(_ word: UInt32) -> (String, String)? {
        let bytes = (0..<4).map { UInt8((word >> ($0 * 8)) & 0xff) }
        guard let detail = engine.disassemble(Data(bytes), address: 0).first?.detail else { return nil }
        return SwiftErrorExitProof.fullWidthMove(detail).map { ($0.destination, $0.source) }
    }
    #expect(try #require(move(0xaa1503f4)) == ("x20", "x21"))   // mov x20, x21
    #expect(move(0x2a1503f4) == nil)                             // mov w20, w21
    #expect(move(0xd2800014) == nil)                             // mov x20, #0
    #expect(move(0x8b150294) == nil)                             // add x20, x20, x21
    #expect(move(0xaa150ff4) == nil)                             // orr x20, xzr, x21, lsl #3
}

/// The compiled shape: `combined()` calls `bump()` first and hands
/// `count()` a copy of its entry x21 (`mov x19, x21 … mov x21, x19`).
/// throwforward.swift: `let before = bump(); return try count() &+ before`.
@Test func aForwardAfterARestoredErrorRegisterIsResolvedIfPresent() async throws {
    let path = "Fixtures/Sample/libThrowForward.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let combined = try #require(functions.first { $0.displayName.hasPrefix("ThrowForward.Reader.combined(") }).renderStructured()
    #expect(combined.contains("let r0 = ThrowForward.bump()"), Comment(rawValue: combined))
    #expect(combined.contains("return try (") && combined.contains("Reader.count(?) + r0)"), Comment(rawValue: combined))
    #expect(!combined.contains(unresolved), Comment(rawValue: combined))
}

/// Sprint E01-a, second part. The test spelled `cmp x21, #0; b.ne` proves
/// the same two edges as `cbnz x21`.
@Test func aCompareWithZeroIsTheSameTestIfPresent() async throws {
    guard let compared = try await body("compared") else { return }
    #expect(compared == ["let r0 = ErrorEdge.risky(arg0)", "if (error != nil) {", "throw ?", "} else {", "return (r0 + 1)", "}"])
    // Half the register, a compare with 1, and flags a later compare set
    // prove neither edge.
    for name in ["comparedNarrow", "comparedOther", "comparedStale"] {
        let lines = try #require(try await body(name))
        #expect(!lines.contains("throw ?") && !lines.contains { $0.hasPrefix("return ") }, "\(name): \(lines)")
        #expect(lines.filter { $0 == unresolved }.count == 2, "\(name): \(lines)")
    }
}

@Test func theZeroEdgeOfACompareIsReadOnlyFromItsOwnFlags() throws {
    let engine = try #require(CapstoneEngine())
    func zeroEdge(_ words: [UInt32]) -> UInt64? {
        let bytes = words.flatMap { word in (0..<4).map { UInt8((word >> ($0 * 8)) & 0xff) } }
        let instructions = engine.disassemble(Data(bytes), address: 0).map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        }
        let end = UInt64(words.count * 4)
        let taken = instructions.last?.branchTarget ?? 0
        return SwiftErrorExitProof.zeroEdgeOfCompare(
            in: BasicBlock(startAddress: 0, instructions: instructions, successors: [taken, end]), key: "x21")
    }
    let cmpZero: UInt32 = 0xf10002bf       // cmp x21, #0
    // b.ne +0x20 at 4: zero falls through to 8. b.eq: zero is taken.
    #expect(zeroEdge([cmpZero, 0x54000101]) == 8)
    #expect(zeroEdge([cmpZero, 0x54000100]) == 0x24)
    #expect(zeroEdge([cmpZero, 0x5400010b]) == nil)              // b.lt
    #expect(zeroEdge([0x710002bf, 0x54000101]) == nil)           // cmp w21, #0
    #expect(zeroEdge([0xf10006bf, 0x54000101]) == nil)           // cmp x21, #1
    #expect(zeroEdge([0xf100029f, 0x54000101]) == nil)           // cmp x20, #0
    #expect(zeroEdge([0xb10002bf, 0x54000101]) == nil)           // cmn x21, #0: only `cmp` is read
    #expect(zeroEdge([cmpZero, 0xf1000c1f, 0x54000101]) == nil)  // cmp x0, #3 after it
    #expect(zeroEdge([cmpZero, 0xaa1403f5, 0x54000101]) == nil)  // mov x21, x20 after it
    #expect(zeroEdge([cmpZero, 0xaa0003f3, 0x54000101]) == 12)   // mov x19, x0 between: harmless
}
