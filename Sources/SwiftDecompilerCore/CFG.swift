import Foundation

/// A basic block: a maximal straight-line run of instructions with a single
/// entry and a single exit, plus the addresses it can flow to.
public struct BasicBlock: Sendable {
    public let startAddress: UInt64
    public let instructions: [Instruction]
    /// Start addresses this block can transfer control to (branch target and/or
    /// fall-through). External (out-of-function) targets are included as-is.
    public let successors: [UInt64]
    /// For a block ending in a recovered jump table: the target of each case,
    /// in case order (`successors` holds them deduplicated). Nil otherwise.
    public var switchCases: [UInt64]? = nil
}

/// A CFG edge: from the last instruction of a block to a block start.
struct CFGEdge: Hashable, Sendable {
    let from: UInt64
    let to: UInt64
}

public extension DisassembledFunction {
    /// Recover the function's basic blocks from Capstone control-flow info.
    /// Requires instructions to carry `controlFlow` (the Capstone-enriched path);
    /// otherwise returns a single block. A view of `FunctionCFG`, which owns
    /// the algorithm.
    func basicBlocks() -> [BasicBlock] {
        basicBlocks(consumer: "basic-blocks")
    }

    internal func basicBlocks(consumer: String) -> [BasicBlock] {
        controlFlowGraph.basicBlocks(of: self, consumer: consumer)
    }

    /// Render the function as a control-flow graph: basic blocks with `loc_<addr>`
    /// labels and successor edges.
    func renderCFG() -> String {
        var lines = ["\(displayName):  // \(symbol) @ 0x\(String(startAddress, radix: 16))"]
        lines += foldedSymbolNote(indent: "  ")
        if let objcMethod { lines.append("  // \(objcMethod.signature)") }
        if instructions.isEmpty { lines.append("  \(Self.noDecodedInstructionNote)") }
        let cfg = controlFlowGraph
        cfg.observeUse(of: self, consumer: "cfg-renderer")
        for block in cfg.blocks {
            lines.append("  loc_\(String(block.startAddress, radix: 16)):")
            for insn in instructions[block.range] {
                var line = "    \(String(insn.address, radix: 16)):  \(insn.text)"
                if let annotation = insn.annotation, !insn.text.contains(annotation) {
                    line += "  ; \(annotation)"
                }
                lines.append(line)
            }
            if !block.successorAddresses.isEmpty {
                let edges = block.successorAddresses.map { "loc_\(String($0, radix: 16))" }.joined(separator: ", ")
                lines.append("    → \(edges)")
            }
        }
        return lines.joined(separator: "\n")
    }
}

extension Instruction {
    /// Trap termination, shared by the CFG and both pseudocode renderers.
    var isTrap: Bool {
        let mnemonic = text.prefix { $0 != " " && $0 != "\t" }
        return mnemonic == "brk" || mnemonic == "udf" || mnemonic == "trap"
    }

    /// Nothing runs after this instruction in the function: a trap, or a
    /// call proved to be a runtime entry point declared never to return.
    /// The compiler puts no trap after such a call, so the block laid out
    /// next is not its continuation (`bl swift_errorInMain` followed by
    /// another branch's `mark(2); ret` read `swift_errorInMain(); mark(2)`).
    var endsExecution: Bool {
        isTrap || facts.neverReturns
    }
}
