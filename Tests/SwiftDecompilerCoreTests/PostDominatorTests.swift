import Testing
@testable import SwiftDecompilerCore

/// The post-dominator sets moved from `Set<Int>` to `BitSet` for memory. The
/// answer must not move with them, ties included: this is the `Set<Int>`
/// algorithm as it was, kept as the reference.
private func referencePostDominators(count: Int, exit: Int, forward: [[Int]]) -> [Int] {
    guard count > 0 else { return [] }
    let universe = Set(0...exit)
    var pd = [Set<Int>](repeating: universe, count: count + 1)
    pd[exit] = [exit]
    var changed = true
    while changed {
        changed = false
        for node in (0..<count).reversed() {
            let succ = forward[node].isEmpty ? [exit] : forward[node]
            var meet = succ.map { pd[$0] }.reduce(universe) { $0.intersection($1) }
            meet.insert(node)
            if meet != pd[node] { pd[node] = meet; changed = true }
        }
    }
    return (0..<count).map { node in
        pd[node].subtracting([node]).max(by: { (pd[$0].count, -$0) < (pd[$1].count, -$1) }) ?? exit
    }
}

@Test func postDominatorsMatchTheSetAlgorithmOnRandomGraphs() {
    var state: UInt64 = 0x9e3779b97f4a7c15
    func next(_ bound: Int) -> Int {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Int((state >> 33) % UInt64(bound))
    }
    for round in 0..<400 {
        let count = 1 + next(40)
        // Any edges, backward ones too: a cycle no forward pass removes is
        // where two blocks tie, and the tie goes to the lower index.
        let forward: [[Int]] = (0..<count).map { node in
            switch next(6) {
            case 0: return []
            case 1: return [next(count)]
            case 2: return [next(count), next(count)]
            case 3: return [min(node + 1, count - 1)]
            case 4: return [min(node + 1, count - 1), next(count)]
            default: return [min(node + 1 + next(3), count - 1), min(node + 1 + next(5), count - 1), next(count)]
            }
        }
        let expected = referencePostDominators(count: count, exit: count, forward: forward)
        #expect(ControlFlowStructure.postDominators(count: count, exit: count, forward: forward) == expected, "round \(round)")
    }
    #expect(ControlFlowStructure.postDominators(count: 0, exit: 0, forward: []).isEmpty)
}
