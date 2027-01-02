import Foundation

/// Output format for CLI commands.
public enum OutputFormat: String, Sendable, CaseIterable {
    case text
    case json
}

// MARK: - JSON DTOs (addresses rendered as hex strings for readability)

private struct InstructionDTO: Encodable {
    let address: String
    let text: String
    let annotation: String?
    /// Control-flow class ("branch"/"call"/"return"/…); omitted when sequential.
    let controlFlow: String?
    let branchTarget: String?
    /// Recovered call arguments (x0…), when value-tracking inferred them.
    let arguments: [String]?
    /// Source-like statement recovered for this instruction, when any.
    let statement: String?
    /// The typed facts the text views read, each absent where it does not
    /// apply. For a call or a branch to a named function: its name.
    let callee: String?
    /// The receiver a layout placed for the call.
    let receiver: String?
    /// True for a call to an instance member whose receiver no layout
    /// placed: the text views print `self: ?`.
    let receiverUnplaced: Bool?
    /// For a conditional branch whose comparison was rebuilt: it.
    let condition: String?
    /// True for a store the pseudocode views show nothing for and no
    /// rule explains hiding.
    let storeUnexplained: Bool?
}

private struct BlockDTO: Encodable {
    let address: String
    let successors: [String]
}

private struct ObjCMethodDTO: Encodable {
    let owner: String
    let `class`: String
    let category: String?
    let selector: String
    let kind: String
    let typeEncoding: String
    let signature: String
}

private struct AsyncFuncletDTO: Encodable {
    /// Entry funclet address; absent when no parent was recovered.
    let parent: String?
    /// 0 for the entry funclet, 1… for resume funclets in chain order.
    let ordinal: Int
    /// "await-return", "continuation", or "unknown"; absent for the entry.
    let kind: String?
    /// The funclet whose suspension this one continues; absent when several
    /// suspensions of the chain continue into it.
    let predecessor: String?
    /// Every funclet of the chain, entry first.
    let chain: [String]
    /// The runtime wait that resumes this continuation, when not a hop.
    let resumedBy: String?
    /// Entries of every chain that resumes into this funclet, when more than
    /// one does (identical code folding) and so none owns it.
    let sharedBy: [String]?
    /// Present only for an entry independently proven to suspend nowhere.
    let suspendsNowhere: Bool?
    /// Present only where `chain` is proven to be every funclet of the
    /// function; absent, it is what was recovered and may be short.
    let chainIsWhole: Bool?
}

private struct FunctionDTO: Encodable {
    let name: String
    let symbol: String
    let address: String
    /// How the name/boundary was recovered: "symbol", "metadata",
    /// "objc-metadata", "address", "folded-symbols", or "async-funclet".
    let source: String
    /// Runtime method identity/signature when this function is an ObjC IMP.
    let objectiveC: ObjCMethodDTO?
    /// Place in an async function's funclet chain, when this is one.
    let async: AsyncFuncletDTO?
    /// The declaration this function is the dynamic replacement for, by
    /// the image's replacement records; absent for any other function.
    let replaces: String?
    /// How many of its stores the pseudocode views do not show and no
    /// rule explains hiding: the count their note gives. Absent for none.
    let unexplainedStores: Int?
    /// The bound at which the value tracer gave up on this function
    /// (`fixpoint cap`, `state budget`): nothing in it was analysed.
    let analysisStoppedAt: String?
    let instructions: [InstructionDTO]
    /// Basic blocks (control-flow graph) recovered via Capstone.
    let blocks: [BlockDTO]
}

private struct FunctionsDTO: Encodable {
    let schema = JSONSchema.disasm.rawValue
    let functions: [FunctionDTO]
}

private struct DeclarationsDTO: Encodable {
    let schema = JSONSchema.dump.rawValue
    let declarations: [String]
}

private struct ReportDTO: Encodable {
    let schema = JSONSchema.analyze.rawValue
    let declarations: [String]
    let objc: [String]
    let functions: [FunctionDTO]
    /// Why disassembly failed, when it did: never an empty `functions` alone.
    let disassemblyError: String?
}

private struct ObjCReportDTO: Encodable {
    let schema = JSONSchema.objc.rawValue
    let headers: [String]
    /// Absent when only the headers were asked for.
    let methods: [FunctionDTO]?
}

private func hex(_ value: UInt64) -> String { "0x" + String(value, radix: 16) }

private func jsonEncode<T: Encodable>(_ value: T) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    // A DTO of strings and numbers always encodes. Failing here is a
    // programmer error, never an empty document.
    guard let data = try? encoder.encode(value) else { preconditionFailure("a JSON output did not encode") }
    return String(decoding: data, as: UTF8.self)
}

private extension DisassembledFunction {
    var dto: FunctionDTO {
        let cfg = controlFlowGraph
        cfg.observeUse(of: self, consumer: "json-output")
        return FunctionDTO(
            name: displayName,
            symbol: symbol,
            address: hex(startAddress),
            source: source.rawValue,
            objectiveC: objcMethod.map {
                ObjCMethodDTO(
                    owner: $0.ownerName,
                    class: $0.className,
                    category: $0.categoryName,
                    selector: $0.selector,
                    kind: $0.isClassMethod ? "class" : "instance",
                    typeEncoding: $0.typeEncoding,
                    signature: $0.signature
                )
            },
            async: asyncFunclet.map {
                AsyncFuncletDTO(
                    parent: $0.parent.map(hex), ordinal: $0.ordinal, kind: $0.kind?.rawValue,
                    predecessor: $0.predecessor.map(hex), chain: $0.chain.map(hex),
                    resumedBy: $0.resumedBy, sharedBy: $0.sharedBy.isEmpty ? nil : $0.sharedBy.map(hex),
                    suspendsNowhere: $0.suspendsNowhere ? true : nil,
                    chainIsWhole: $0.chainIsWhole ? true : nil
                )
            },
            replaces: replacedDeclaration,
            unexplainedStores: { $0 == 0 ? nil : $0 }(instructions.count { $0.facts.storeUnexplained }),
            analysisStoppedAt: instructions.first?.facts.analysisAbandoned,
            instructions: instructions.map {
                InstructionDTO(
                    address: hex($0.address),
                    text: $0.text,
                    annotation: $0.facts.calleeRole != nil
                        ? DisassembledFunction.namingCalleeRole(in: $0.annotation, of: $0) : $0.annotation,
                    controlFlow: ($0.controlFlow == nil || $0.controlFlow == .sequential)
                        ? nil : $0.controlFlow?.rawValue,
                    // A virtual call's slot proves the method, not the
                    // code reached: the declared implementation's address
                    // is no target of the `blr`.
                    branchTarget: $0.facts.isVirtualDispatch ? nil : $0.branchTarget.map(hex),
                    arguments: $0.callArguments,
                    statement: DisassembledFunction.pseudoStatement(of: $0, hideRuntime: true),
                    callee: $0.callee,
                    receiver: $0.callSelf,
                    receiverUnplaced: $0.facts.receiverUnplaced ? true : nil,
                    condition: $0.condition,
                    storeUnexplained: $0.facts.storeUnexplained ? true : nil
                )
            },
            blocks: cfg.blocks.map {
                BlockDTO(address: hex($0.startAddress), successors: $0.successorAddresses.map(hex))
            }
        )
    }
}

public extension Array where Element == DisassembledFunction {
    /// The disassembled functions (`swiftdc-disasm/1`).
    func jsonString() -> String { jsonEncode(FunctionsDTO(functions: map(\.dto))) }
}

/// Split a reconstructed-declarations dump into individual declaration blocks
/// (separated by blank lines), for structured output.
public func declarationBlocks(_ dump: String) -> [String] {
    dump.components(separatedBy: "\n\n")
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
}

/// JSON object combining Swift declarations, ObjC headers, and functions.
public func reportJSON(declarations: String, objc: [String], functions: [DisassembledFunction],
                       disassemblyError: String? = nil) -> String {
    jsonEncode(ReportDTO(declarations: declarationBlocks(declarations), objc: objc, functions: functions.map(\.dto),
                         disassemblyError: disassemblyError))
}

/// Objective-C headers plus their recovered IMP implementations.
public func objcReportJSON(headers: [String], methods: [DisassembledFunction]) -> String {
    jsonEncode(ObjCReportDTO(headers: headers, methods: methods.map(\.dto)))
}

/// The declaration blocks of a declarations dump (`swiftdc-dump/1`).
public func declarationsJSON(_ dump: String) -> String {
    jsonEncode(DeclarationsDTO(declarations: declarationBlocks(dump)))
}

/// Objective-C headers alone (`swiftdc-objc/1` with no `methods`).
public func objcHeadersJSON(_ headers: [String]) -> String {
    jsonEncode(ObjCReportDTO(headers: headers, methods: nil))
}
