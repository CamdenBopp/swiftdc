import Foundation

/// Which blocks every path from the entry must pass through.
///
/// Block `a` dominates block `b` when every path from the entry to `b`
/// goes through `a`. A block dominates itself. The immediate dominator of
/// `b` is the closest block other than `b` that dominates it, and the
/// dominance frontier of `a` is where its dominance ends: the blocks `b`
/// with a predecessor `a` dominates, that `a` does not strictly dominate.
/// A value defined in `a` can meet another definition first at `a`'s
/// frontier, which is where a join of the two belongs.
///
/// A block no path from the entry reaches (a landing pad only the
/// unwinder enters, bytes after a trap) has no dominator and dominates
/// nothing but itself: no claim is made about it.
///
/// Computed by Cooper, Harvey and Kennedy's iterative algorithm ("A
/// Simple, Fast Dominance Algorithm", 2001) over the graph's successor
/// edges. Nothing here depends on set or dictionary order.
struct Dominators: Sendable, Equatable {
    typealias BlockID = FunctionCFG.BlockID

    /// Each block's immediate dominator. Nil for the entry and for a
    /// block the entry does not reach.
    let immediate: [BlockID?]
    /// Each block's dominance frontier, ascending. Empty for a block the
    /// entry does not reach.
    let frontier: [[BlockID]]
    /// Whether the entry reaches each block.
    let reachable: [Bool]
    /// Each reachable block's depth in the dominator tree: 0 for the
    /// entry. Lets `dominates` walk up from the deeper block only.
    private let depth: [Int]
    /// The reached blocks in reverse post-order: a block comes after its
    /// immediate dominator.
    let order: [BlockID]

    /// The dominators of a graph given as each node's successors, with
    /// node 0 the entry. A successor outside `0..<count` is ignored.
    init(successors: [[Int]]) {
        (immediate, frontier, reachable, depth, order) = Self.compute(successors)
    }

    private static func compute(
        _ successors: [[Int]]
    ) -> (immediate: [BlockID?], frontier: [[BlockID]], reachable: [Bool], depth: [Int], order: [BlockID]) {
        let count = successors.count
        var reachable = [Bool](repeating: false, count: count)
        var immediate = [BlockID?](repeating: nil, count: count)
        var frontier = [[BlockID]](repeating: [], count: count)
        var depth = [Int](repeating: 0, count: count)
        guard count > 0 else { return (immediate, frontier, reachable, depth, []) }

        // Post-order from the entry, without recursion: a function can
        // have tens of thousands of blocks in a chain.
        var postorder: [Int] = []
        postorder.reserveCapacity(count)
        var stack: [(node: Int, next: Int)] = [(0, 0)]
        reachable[0] = true
        while let top = stack.last {
            let edges = successors[top.node]
            if top.next < edges.count {
                stack[stack.count - 1].next += 1
                let successor = edges[top.next]
                if successor >= 0, successor < count, !reachable[successor] {
                    reachable[successor] = true
                    stack.append((successor, 0))
                }
            } else {
                postorder.append(top.node)
                stack.removeLast()
            }
        }
        var number = [Int](repeating: -1, count: count)
        for (index, node) in postorder.enumerated() { number[node] = index }
        var predecessors = [[Int]](repeating: [], count: count)
        for node in 0..<count where reachable[node] {
            for successor in successors[node] where successor >= 0 && successor < count {
                predecessors[successor].append(node)
            }
        }

        // idom, as indices; the entry is its own until the end.
        var idom = [Int](repeating: -1, count: count)
        idom[0] = 0
        func intersect(_ first: Int, _ second: Int) -> Int {
            var a = first, b = second
            while a != b {
                while number[a] < number[b] { a = idom[a] }
                while number[b] < number[a] { b = idom[b] }
            }
            return a
        }
        var changed = true
        while changed {
            changed = false
            for node in postorder.reversed() where node != 0 {
                var candidate = -1
                for predecessor in predecessors[node] where idom[predecessor] != -1 {
                    candidate = candidate == -1 ? predecessor : intersect(predecessor, candidate)
                }
                if candidate != idom[node] { idom[node] = candidate; changed = true }
            }
        }
        for node in postorder.reversed() where node != 0 {
            immediate[node] = idom[node]
            depth[node] = depth[idom[node]] + 1
        }

        // Frontiers: walk up from each predecessor of `node` until the
        // block that strictly dominates it. Every block passed on the way
        // dominates that predecessor and not `node`.
        var seen = [Int](repeating: -1, count: count)
        for node in 0..<count {
            for predecessor in predecessors[node] {
                var runner: Int? = predecessor
                while let current = runner, current != immediate[node] {
                    // `seen` marks (current, node) pairs already recorded
                    // for this node, so a repeated edge adds nothing.
                    if seen[current] != node {
                        seen[current] = node
                        frontier[current].append(node)
                    }
                    runner = immediate[current]
                }
            }
        }
        return (immediate, frontier, reachable, depth, postorder.reversed())
    }

    /// Whether every path from the entry to `block` passes through
    /// `dominator`. False when the entry reaches either of them not at
    /// all, except that a block dominates itself: an unreached block has
    /// depth 0 and no immediate dominator, so the walk ends on itself.
    func dominates(_ dominator: BlockID, _ block: BlockID) -> Bool {
        guard immediate.indices.contains(dominator), immediate.indices.contains(block) else { return false }
        var current = block
        while depth[current] > depth[dominator], let up = immediate[current] { current = up }
        return current == dominator
    }
}

extension FunctionCFG {
    /// The dominators of this graph from its entry block.
    func dominators() -> Dominators { Dominators(successors: blocks.map(\.successorIDs)) }
}
