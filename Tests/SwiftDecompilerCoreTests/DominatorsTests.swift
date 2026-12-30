import Foundation
import Testing
@testable import SwiftDecompilerCore

/// The definitions, computed the slow way: `a` dominates `b` when
/// removing `a` cuts `b` off from the entry.
private struct BruteDominators {
    let reachable: [Bool]
    /// `dominates[a][b]`
    let dominates: [[Bool]]

    init(successors: [[Int]]) {
        let count = successors.count
        func reach(without removed: Int?) -> [Bool] {
            var seen = [Bool](repeating: false, count: count)
            guard count > 0, removed != 0 else { return seen }
            var work = [0]
            seen[0] = true
            while let node = work.popLast() {
                for next in successors[node] where next >= 0 && next < count && next != removed && !seen[next] {
                    seen[next] = true
                    work.append(next)
                }
            }
            return seen
        }
        let all = reach(without: nil)
        reachable = all
        dominates = (0..<count).map { a in
            let cut = reach(without: a)
            return (0..<count).map { b in a == b || (all[a] && all[b] && !cut[b]) }
        }
    }

    func immediate(_ block: Int) -> Int? {
        guard reachable[block] else { return nil }
        let strict = dominates.indices.filter { $0 != block && dominates[$0][block] }
        // The closest: the one every other strict dominator dominates.
        return strict.first { candidate in strict.allSatisfy { dominates[$0][candidate] } }
    }

    func frontier(_ block: Int, successors: [[Int]]) -> [Int] {
        guard reachable[block] else { return [] }
        return dominates.indices.filter { target in
            reachable[target] && !(block != target && dominates[block][target])
                && successors.indices.contains { pred in
                    reachable[pred] && successors[pred].contains(target) && dominates[block][pred]
                }
        }
    }
}

private func agree(_ successors: [[Int]], _ label: @autoclosure () -> String) -> Bool {
    let fast = Dominators(successors: successors), slow = BruteDominators(successors: successors)
    var same = true
    func check(_ condition: Bool, _ what: @autoclosure () -> String) {
        if !condition { same = false; Issue.record("\(label()): \(what()) in \(successors)") }
    }
    check(fast.reachable == slow.reachable, "reachable")
    for block in successors.indices {
        check(fast.immediate[block] == slow.immediate(block), "idom of \(block)")
        check(fast.frontier[block] == slow.frontier(block, successors: successors), "frontier of \(block)")
        for other in successors.indices {
            check(fast.dominates(block, other) == slow.dominates[block][other], "\(block) dominates \(other)")
        }
    }
    return same
}

@Test func dominatorsOfHandBuiltGraphs() {
    // A diamond: 0 → 1, 2 → 3.
    let diamond = Dominators(successors: [[1, 2], [3], [3], []])
    #expect(diamond.immediate == [nil, 0, 0, 0])
    #expect(diamond.frontier == [[], [3], [3], []])
    #expect(diamond.dominates(0, 3) && !diamond.dominates(1, 3) && diamond.dominates(3, 3))

    // A loop: 0 → 1 → 2 → 1, 2 → 3. The header is in its own frontier.
    let loop = Dominators(successors: [[1], [2], [1, 3], []])
    #expect(loop.immediate == [nil, 0, 1, 2])
    #expect(loop.frontier == [[], [1], [1], []])

    // Two entries into one cycle (irreducible): neither 1 nor 2 dominates the other.
    let irreducible = Dominators(successors: [[1, 2], [2], [1, 3], []])
    #expect(irreducible.immediate == [nil, 0, 0, 2])
    #expect(irreducible.frontier == [[], [2], [1], []])
    #expect(!irreducible.dominates(1, 2) && !irreducible.dominates(2, 1))

    // Block 2 is reached only from block 3, which nothing reaches.
    let orphan = Dominators(successors: [[1], [], [1], [2]])
    #expect(orphan.reachable == [true, true, false, false])
    #expect(orphan.immediate == [nil, 0, nil, nil])
    #expect(orphan.frontier == [[], [], [], []])
    // An unreached block dominates itself and nothing else, and nothing dominates it.
    #expect(orphan.dominates(2, 2) && !orphan.dominates(3, 2) && !orphan.dominates(0, 2) && !orphan.dominates(2, 1))

    // The entry is a loop header: it is in its own frontier.
    let selfLoop = Dominators(successors: [[0, 1], []])
    #expect(selfLoop.immediate == [nil, 0])
    #expect(selfLoop.frontier == [[0], []])

    // An edge listed twice, and a successor outside the graph.
    let repeated = Dominators(successors: [[1, 1, 2], [3, 9, -1], [3, 3], []])
    #expect(repeated.immediate == [nil, 0, 0, 0])
    #expect(repeated.frontier == [[], [3], [3], []])

    #expect(Dominators(successors: []).immediate.isEmpty)
    #expect(!Dominators(successors: []).dominates(0, 0))
    #expect(!diamond.dominates(4, 0) && !diamond.dominates(0, 4) && !diamond.dominates(-1, 0))
    for graph in [[[1, 2], [3], [3], []], [[1], [2], [1, 3], []], [[1, 2], [2], [1, 3], []],
                  [[1], [], [1], [2]], [[0, 1], []], [[1, 1, 2], [3, 9, -1], [3, 3], []]] {
        #expect(agree(graph, "hand-built"))
    }
}

/// A chain of 60,000 blocks: no recursion, and the walk up is by depth.
@Test func dominatorsOfALongChain() {
    let count = 60_000
    let chain = Dominators(successors: (0..<count).map { $0 + 1 < count ? [$0 + 1] : [] })
    #expect(chain.immediate[count - 1] == count - 2)
    #expect(chain.dominates(0, count - 1) && chain.dominates(count / 2, count - 1) && !chain.dominates(count - 1, 0))
    let frontiers = chain.frontier.reduce(0) { $0 + $1.count }
    #expect(frontiers == 0)
}

/// Random graphs of up to twelve blocks, from a fixed generator so a
/// failure names a graph that fails again.
@Test func dominatorsAgreeWithTheDefinitionOnRandomGraphs() {
    var state: UInt64 = 0x9E37_79B9_7F4A_7C15
    func next(_ bound: Int) -> Int {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Int((state >> 33) % UInt64(bound))
    }
    for round in 0..<600 {
        let count = 1 + next(12)
        let graph = (0..<count).map { _ in (0..<next(4)).map { _ in next(count) } }
        guard agree(graph, "random \(round)") else { return }
    }
}

/// Every function of a fifth of the fixtures, against the definition
/// (2026-12-30: 9,286 functions, 876 with a frontier, 32 with a loop
/// header in its own). A function over 150 blocks would be left to the
/// fast algorithm alone, the definition being quadratic; none is.
@Test func dominatorsAgreeWithTheDefinitionOnTheFixturesIfPresent() async throws {
    let directory = "Fixtures/Sample"
    let images = ((try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? [])
        .filter { $0.hasSuffix(".dylib") }.sorted()
    guard !images.isEmpty else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "no fixtures")
        return
    }
    var compared = 0, skipped = 0, joins = 0, loops = 0
    // `SWIFTDC_DOMINATORS_ALL=1` compares every fixture (minutes).
    let step = ProcessInfo.processInfo.environment["SWIFTDC_DOMINATORS_ALL"] == nil ? 10 : 1
    // Sampled by a hash of the name, so adding a fixture adds at most
    // itself: sampled by position, one new library moved every image
    // after it and the sample fell to 20 loop headers.
    func sampled(_ name: String) -> Bool {
        step == 1 || name.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 } % 5 == 0
    }
    for image in images where sampled(image) {
        let functions = try await withStableDependencies {
            try await Disassembler(preset: .default).disassemble(path: "\(directory)/\(image)")
        }
        for function in functions {
            let cfg = FunctionCFG(function)
            guard cfg.blocks.count <= 150 else { skipped += 1; continue }
            let successors = cfg.blocks.map(\.successorIDs)
            let dominators = cfg.dominators()
            #expect(dominators == Dominators(successors: successors))
            guard agree(successors, "\(image) \(function.symbol)") else { return }
            compared += 1
            joins += dominators.frontier.contains { !$0.isEmpty } ? 1 : 0
            loops += dominators.frontier.indices.contains { dominators.frontier[$0].contains($0) } ? 1 : 0
        }
    }
    // The sample must hold real shapes, or agreement says nothing.
    #expect(compared > 2_000, "compared \(compared), skipped \(skipped)")
    #expect(joins > 300, "joins \(joins)")
    #expect(loops > 20, "loops \(loops)")
    #expect(skipped * 20 < compared, "skipped \(skipped) of \(compared + skipped)")
    if step == 1 || ProcessInfo.processInfo.environment["SWIFTDC_DOMINATORS_PRINT"] != nil { print("dominators: compared \(compared), skipped \(skipped), joins \(joins), loops \(loops)") }
}
