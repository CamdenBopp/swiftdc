import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Compare observable block visits from the CFG with an independent interpreter
/// of the emitted control constructs. Markers deliberately make each block
/// observable, so an omitted, repeated or misordered path cannot hide behind a
/// plausible-looking brace layout. This exercises structuring, not value recovery.
private struct FlowCase: Sendable {
    let name: String
    let edges: [[Int]]
    var switches: Set<Int> = []
    var depth: Int = ControlFlowStructure.defaultMaxDepth
    var silent: Set<Int> = []

    var blocks: [BasicBlock] {
        edges.enumerated().map { node, targets in
            let address = UInt64(0x100 + node * 0x10)
            var instructions: [Instruction] = silent.contains(node) ? [] : [Instruction(address: address, text: "nop",
                facts: .init(statement: .assignment("visit_\(node)()")))]
            let destinations = targets.map { UInt64(0x100 + $0 * 0x10) }
            if targets.isEmpty {
                instructions.append(Instruction(address: address + 4, text: "ret", controlFlow: .return))
            } else if switches.contains(node) {
                instructions.append(Instruction(address: address + 4, text: "br x16", controlFlow: .branch))
            } else if targets.count == 1 {
                instructions.append(Instruction(address: address + 4, text: "b", controlFlow: .branch,
                    branchTarget: destinations[0]))
            } else {
                instructions.append(Instruction(address: address + 4, text: "cbz x0", controlFlow: .conditionalBranch,
                    branchTarget: destinations[0], facts: .init(condition: "c\(node)")))
            }
            return BasicBlock(startAddress: address, instructions: instructions,
                successors: switches.contains(node) ? Array(Set(destinations)).sorted() : destinations,
                switchCases: switches.contains(node) ? destinations : nil)
        }
    }
}

private let flowCases: [FlowCase] = [
    .init(name: "pure-while-header", edges: [[1, 3], [2], [0], []], silent: [0]),
    .init(name: "empty-diamond-arms", edges: [[1, 2], [3], [3], [4, 5], [], []], silent: [1, 2]),
    .init(name: "empty-loop-latch", edges: [[1, 3], [2], [0], []], silent: [2]),
    .init(name: "pure-nested-headers", edges: [[1, 5], [2, 4], [1, 3], [0], [0], []], silent: [0, 1]),
    .init(name: "diamond", edges: [[1, 2], [3], [3], []]),
    .init(name: "shared-return", edges: [[1, 2], [3, 4], [3, 5], [], [], []]),
    .init(name: "nested-diamond", edges: [[1, 4], [2, 3], [5], [5], [5], []]),
    .init(name: "self-loop", edges: [[0, 1], []]),
    .init(name: "pretested-loop", edges: [[1, 3], [2], [0], []]),
    .init(name: "bottom-tested-loop", edges: [[1], [0, 2], []]),
    .init(name: "loop-with-continue", edges: [[1, 4], [0, 2], [3], [0], []]),
    .init(name: "multi-exit-loop", edges: [[1, 3], [2, 4], [0], [], []]),
    .init(name: "nested-loop", edges: [[1, 5], [2, 4], [1, 3], [0], [0], []]),
    .init(name: "inner-exits-both", edges: [[1, 5], [2, 5], [1, 3], [4], [0], []]),
    .init(name: "irreducible-two-entry", edges: [[1, 2], [2, 3], [1, 3], []]),
    .init(name: "irreducible-side-entry", edges: [[1, 2], [3], [3, 4], [1, 4], []]),
    .init(name: "switch-merge", edges: [[1, 2, 1], [3], [3], []], switches: [0]),
    .init(name: "switch-loop-exit", edges: [[1], [3, 2], [0], []], switches: [1]),
    .init(name: "switch-inner-loop", edges: [[1], [2, 5], [3, 4], [2], [0], []], switches: [1]),
    .init(name: "nested-switch-leaves-middle", edges: [[1, 8], [2, 7], [3, 6], [4, 7], [2], [8], [1], [0], []], switches: [3]),
    .init(name: "depth-deferred", edges: [[1, 2], [3, 4], [4], [5], [5], []], depth: 1),
]

private struct FlowChoices {
    let seed: Int
    var counts: [Int: Int] = [:]
    mutating func next(_ alternatives: Int, at node: Int) -> Int {
        let count = counts[node, default: 0]
        counts[node] = count + 1
        // Per-node streams keep a removed no-op test from changing unrelated
        // predicates. Each visit can still change the same predicate's value.
        return ((seed >> ((count + node) % 8)) & 0xff) % alternatives
    }
}

private struct FlowTrace: Equatable {
    var visits: [Int] = []
    var returned = false
}

private func graphTrace(_ graph: FlowCase, seed: Int) throws -> FlowTrace {
    var result = FlowTrace(), node = 0, choices = FlowChoices(seed: seed)
    for _ in 0..<10000 {
        if !graph.silent.contains(node) { result.visits.append(node) }
        if result.visits.count >= 40 { return result }
        let successors = graph.edges[node]
        if successors.isEmpty { result.returned = true; return result }
        node = successors.count == 1 ? successors[0] : successors[choices.next(successors.count, at: node)]
    }
    throw FlowOracleError.budget
}

private enum FlowOracleError: Error { case unsupported(String), malformed(String), budget }

/// Interpret only the small language emitted by these marked graphs. Unknown
/// syntax fails the test rather than silently treating it as a no-op. This is a
/// control-flow oracle, independent of the structurer's dominance/loop analysis.
private func structuredTrace(_ raw: [String], seed: Int) throws -> FlowTrace {
    struct Scope {
        let start: Int
        let end: Int
        let alternate: Int?
        let kind: String
    }
    let lines = raw.map { $0.trimmingCharacters(in: .whitespaces) }
    let indents = raw.map { $0.prefix(while: { $0 == " " }).count }
    var scopes: [Scope] = [], labels: [String: Int] = [:]
    for i in lines.indices {
        let line = lines[i]
        if line.hasPrefix("loc_") {
            let label = String(line.prefix(while: { $0 != ":" }))
            guard labels[label] == nil else { throw FlowOracleError.malformed("duplicate " + label) }
            labels[label] = i
        }
        let kind: String
        if line.hasPrefix("if (") { kind = "if" }
        else if line.hasPrefix("while (") { kind = "while" }
        else if line == "do {" { kind = "do" }
        else if line == "switch (?) {" { kind = "switch" }
        else { continue }
        let closers = lines.indices.dropFirst(i + 1).filter {
            indents[$0] == indents[i] && lines[$0].hasPrefix("}")
        }
        guard let close = closers.first else { throw FlowOracleError.malformed(line) }
        let alternate = lines[close] == "} else {" ? close : nil
        guard let end = alternate == nil ? close : closers.dropFirst().first else {
            throw FlowOracleError.malformed(line)
        }
        scopes.append(Scope(start: i, end: end, alternate: alternate, kind: kind))
    }
    func enclosing(_ pc: Int, kinds: Set<String>) throws -> Scope {
        guard let scope = scopes.filter({ $0.start < pc && pc <= $0.end && kinds.contains($0.kind) })
            .max(by: { $0.start < $1.start }) else { throw FlowOracleError.malformed(lines[pc]) }
        return scope
    }
    var result = FlowTrace(), choices = FlowChoices(seed: seed), pc = 1
    func condition(_ line: String, choices: inout FlowChoices) throws -> Bool {
        guard let left = line.firstIndex(of: "("), let right = line.lastIndex(of: ")") else {
            throw FlowOracleError.malformed(line)
        }
        let text = String(line[line.index(after: left)..<right])
        if text == "true" { return true }
        let inverted = text.hasPrefix("!")
        let name = inverted ? String(text.dropFirst()) : text
        guard name.hasPrefix("c"), let node = Int(name.dropFirst()) else {
            throw FlowOracleError.unsupported(text)
        }
        let value = choices.next(2, at: node) == 0
        return inverted ? !value : value
    }
    for _ in 0..<10000 {
        if result.visits.count >= 40 { return result }
        guard lines.indices.contains(pc) else { throw FlowOracleError.malformed("fell out") }
        let line = lines[pc]
        if line.hasPrefix("visit_"), let node = Int(line.dropFirst(6).dropLast(2)) {
            result.visits.append(node); pc += 1
        } else if line == "return" {
            result.returned = true; return result
        } else if line.hasPrefix("goto ") {
            let target = String(line.dropFirst(5).prefix(while: { !$0.isWhitespace }))
            guard let at = labels[target] else { throw FlowOracleError.malformed(target) }
            pc = at
        } else if line.hasPrefix("loc_") || line == "do {" {
            pc += 1
        } else if line.hasPrefix("if (") || line.hasPrefix("while (") {
            guard let scope = scopes.first(where: { $0.start == pc }) else { throw FlowOracleError.malformed(line) }
            pc = try condition(line, choices: &choices) ? pc + 1 : (scope.alternate ?? scope.end) + 1
        } else if line == "} else {" {
            guard let scope = scopes.first(where: { $0.alternate == pc }) else { throw FlowOracleError.malformed(line) }
            pc = scope.end + 1
        } else if line == "break" {
            pc = try enclosing(pc, kinds: ["while", "do", "switch"]).end + 1
        } else if line == "continue" {
            let scope = try enclosing(pc, kinds: ["while", "do"])
            pc = scope.kind == "do" ? scope.end : scope.start
        } else if line == "switch (?) {" {
            guard let scope = scopes.first(where: { $0.start == pc }) else { throw FlowOracleError.malformed(line) }
            let arms = (pc + 1..<scope.end).filter { indents[$0] == indents[pc] && lines[$0].hasPrefix("case ") }
            let cases = arms.flatMap { at in
                lines[at].dropFirst(5).dropLast().split(separator: ",").compactMap {
                    Int($0.trimmingCharacters(in: .whitespaces)).map { ($0, at) }
                }
            }.sorted { $0.0 < $1.0 }
            guard !cases.isEmpty else { throw FlowOracleError.malformed(line) }
            guard let dispatch = result.visits.last else { throw FlowOracleError.malformed("unmarked switch") }
            pc = cases[choices.next(cases.count, at: dispatch)].1 + 1
        } else if line.hasPrefix("case ") {
            pc = try enclosing(pc, kinds: ["switch"]).end + 1
        } else if line.hasPrefix("}") {
            guard let scope = scopes.first(where: { $0.end == pc }) else { throw FlowOracleError.malformed(line) }
            if scope.kind == "while" { pc = scope.start }
            else if scope.kind == "do" { pc = try condition(line, choices: &choices) ? scope.start + 1 : pc + 1 }
            else { pc += 1 }
        } else { throw FlowOracleError.unsupported(line) }
    }
    throw FlowOracleError.budget
}

@Test(.serialized, arguments: flowCases)
private func smallControlFlowPreservesExecutionTrace(_ graph: FlowCase) throws {
    let lines = ControlFlowStructure(blocks: graph.blocks, maxDepth: graph.depth)
        .renderLines(header: "flow() {", objcLine: nil)
    let text = lines.joined(separator: "\n")
    // Optional test-only evidence output; no effect on the interpreted program.
    if let directory = ProcessInfo.processInfo.environment["SWIFTDC_FLOW_DUMP_DIR"] {
        let url = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try text.write(to: url.appendingPathComponent(graph.name + ".txt"), atomically: true, encoding: .utf8)
    }
    for seed in 0..<256 {
        let expected = try graphTrace(graph, seed: seed)
        let actual = try structuredTrace(lines, seed: seed)
        #expect(actual == expected, "\(graph.name), seed \(seed)\nCFG: \(expected)\nrender: \(actual)\n\(text)")
        if actual != expected { break }
    }
}

/// Validate the oracle against hand-written output before trusting it to judge
/// the structurer. In particular, a switch break and a loop continue have
/// different targets, and a goto can enter an already-emitted labeled block.
@Test private func controlFlowTraceOracleChecksItsOwnTransfers() throws {
    let program = [
        "flow() {", "    while (true) {", "        visit_0()",
        "        switch (?) {", "        case 0:", "            break",
        "        case 1:", "            goto loc_exit", "        }",
        "        visit_1()", "        if (c0) {", "            continue", "        }",
        "        break", "    }", "    loc_exit:", "    visit_2()", "    return", "}",
    ]
    #expect(try structuredTrace(program, seed: 1) == FlowTrace(visits: [0, 2], returned: true))
    #expect(try structuredTrace(program, seed: 2) == FlowTrace(visits: [0, 1, 2], returned: true))
    let repeatProgram = ["flow() {", "    do {", "        visit_0()", "    } while (c0)",
                         "    visit_1()", "    return", "}"]
    #expect(try structuredTrace(repeatProgram, seed: 2) == FlowTrace(visits: [0, 0, 1], returned: true))
    #expect(throws: FlowOracleError.self) {
        try structuredTrace(["flow() {", "    unsupported()", "}"], seed: 0)
    }
}


@Test private func sideEntryCycleDoesNotInventLoop() throws {
    try smallControlFlowPreservesExecutionTrace(.init(
        name: "side-entry-shared-latch", edges: [[1, 2], [1, 2], [3, 1], []]))
}


@Test private func depthFallbackKeepsLoopLabelsUnique() throws {
    try smallControlFlowPreservesExecutionTrace(.init(
        name: "nested-loop-at-depth-boundary", edges: [[1, 3], [0], [3, 2], [2], []], depth: 1))
}


@Test private func jumpTableHeaderIsNotABooleanLoopTest() throws {
    try smallControlFlowPreservesExecutionTrace(.init(
        name: "self-looping-jump-table", edges: [[0, 1, 1], []], switches: [0]))
}

/// A deterministic tiny corpus also covers cycles that do not fit named
/// examples. No fixture availability or host binary is needed for these cases.
private let generatedFlowCases: [FlowCase] = {
    var state: UInt64 = 0x434647
    func next(_ bound: Int) -> Int {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Int((state >> 32) % UInt64(bound))
    }
    return (0..<512).map { index in
        let size = 4 + index % 5
        var switches = Set<Int>()
        var edges: [[Int]] = (0..<size).map { node in
            let first = next(size + 1)
            if index % 8 == 0 && node % 3 == 0 {
                switches.insert(node)
                return [first] + (0..<(2 + next(3))).map { _ in next(size + 1) }
            }
            if next(4) == 0 { return [first] }
            var second = next(size + 1)
            if second == first { second = (second + 1) % (size + 1) }
            return [first, second]
        }
        edges.append([])
        return FlowCase(name: "expanded-\(index)", edges: edges, switches: switches,
                        depth: index % 7 == 0 ? 1 : ControlFlowStructure.defaultMaxDepth)
    }
}()

@Test(.serialized, arguments: generatedFlowCases)
private func tinyGeneratedControlFlowPreservesExecutionTrace(_ graph: FlowCase) throws {
    try smallControlFlowPreservesExecutionTrace(graph)
}


@Test private func switchMergeStillLeavesItsLoop() throws {
    try smallControlFlowPreservesExecutionTrace(.init(
        name: "switch-merge-is-loop-exit", edges: [[3, 3, 1, 0], [0, 2], [5], [3, 0, 5, 3, 5], [5], []], switches: [0, 3]))
}


@Test private func unreachablePredecessorStaysOutsideRotatedLoop() throws {
    try smallControlFlowPreservesExecutionTrace(.init(
        name: "dead-predecessor-of-rotated-loop", edges: [[2, 1], [5, 1], [2, 4], [3, 2], [0], []],
        silent: [0, 4]))
}


@Test private func rotatedInnerLoopLeavesEnclosingStop() throws {
    try smallControlFlowPreservesExecutionTrace(.init(
        name: "rotated-inner-loop-exits-parent", edges: [[4, 4, 0, 1, 0], [0, 2], [4, 3], [1, 1, 3, 2, 4], [5], []],
        switches: [0, 3], silent: [2]))
}
