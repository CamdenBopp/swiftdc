import Foundation
import MachOKit
import MachOSwiftSection
import Demangling
import Synchronization
import Ccapstone

/// A per-run memoization cache for `Disassembler.demangle`.
///
/// Demangling a symbol builds and prints a node tree; the same symbol recurs
/// many times in one run (a definition's own label, the names given to calls
/// that target it, xref edges — ~2.5x on the fixtures, more on frameworks).
/// The stored value is `String?`, so a symbol that demangles to nothing is
/// cached too and a "present but nil" entry is distinguished from an absent one.
/// A `Mutex` keeps it thread-safe so `Disassembler` stays `Sendable`; correct
/// caching relies on demangling being a pure function of (symbol, preset), which
/// is why `Disassembler.preset` is immutable per instance.
final class DemangleCache: Sendable {
    private let store = Mutex<[String: String?]>([:])
    private let kinds = Mutex(NominalTypeEvidence())
    private let presentations = Mutex<[String: String]>([:])

    func rememberPresentation(_ display: String, for semantic: String) {
        presentations.withLock { $0[semantic] = display }
    }
    func presentation(of semantic: String) -> String {
        presentations.withLock { $0[semantic] ?? semantic }
    }

    var nominalTypes: NominalTypeEvidence { kinds.withLock { $0 } }

    func rememberNominalTypes(from node: Node, options: DemangleOptions) {
        var evidence = NominalTypeEvidence()
        evidence.collect(from: node, options: options)
        kinds.withLock { $0.formUnion(evidence) }
    }

    /// The cached result for `key`, computing and storing it on a miss.
    func value(for key: String, compute: (String) -> String?) -> String? {
        if let hit = store.withLock({ $0[key] }) { return hit }
        let result = compute(key)
        store.withLock { $0[key] = result }
        return result
    }
}

/// A single decoded ARM64 instruction.
public struct Instruction: Sendable {
    /// Virtual address of the instruction.
    public let address: UInt64
    /// Raw textual form from the disassembler, e.g. `bl _$s6sample3runyyF`.
    public let text: String
    /// Human-readable annotation (e.g. a demangled call target), if any.
    public let annotation: String?
    /// Control-flow class (from Capstone), when available.
    public let controlFlow: ControlFlow?
    /// Resolved branch/call target (from Capstone), when statically known.
    public let branchTarget: UInt64?
    /// For call instructions: recovered argument values (x0…), rendered, when
    /// value-tracking could infer them.
    public let callArguments: [String]?
    /// For calls to a Swift function: the rendered `self` (x20), when known.
    /// Only set for Swift callees — x20 is `self` under the Swift calling
    /// convention, and merely a callee-saved register everywhere else.
    public let callSelf: String?
    /// The call's result is embedded in a later recovered expression, so flat
    /// pseudocode should not also emit it as a duplicate standalone call.
    public let resultConsumed: Bool
    /// Metadata type of a field read or written by this instruction, when the
    /// access was resolved exactly enough to name it. Objective-C encodings
    /// such as `B` let structured output distinguish booleans from integers.
    public let sourceType: String?
    /// Structured operands from Capstone's detail mode.
    ///
    /// Present on both front-ends: the objdump path already runs the full
    /// Capstone decoder and merges it by address (objdump supplies text,
    /// Capstone supplies semantics), so this is threaded through that same
    /// merge. Nil only where Capstone failed to decode an address objdump
    /// emitted — data in `__text`, or an encoding Capstone doesn't know.
    public let detail: StructuredInsn?
    /// Display-only callee spelling. Semantic consumers retain the full name
    /// in annotation, so hiding argument types cannot change the call ABI.
    public let calleeDisplayName: String?
    /// For a call or branch: the name of its target, fixed where the target
    /// is named (decode, the Capstone merge, the call-target and indirect
    /// target passes) and kept through every rebuild that only adds notes.
    /// A note appended to the annotation later cannot become the callee.
    /// Nil for anything else and for an unnamed target.
    public let callee: String?
    /// What enrichment proved about this instruction, boxed: nearly every
    /// instruction has none, and those pay one pointer for all of them.
    private let factBox: FactBox?

    /// What enrichment proved about this instruction beside its callee.
    /// Each fact is set where its note is appended, kept through every
    /// rebuild that only adds notes (`facts: insn.facts`), and the only
    /// thing renderers read: the annotation spells the same facts for
    /// display, and a note found by splitting it can be a piece of a
    /// rendered string literal. Empty for an instruction built by hand
    /// without any.
    public var facts: Facts { factBox?.facts ?? Facts() }
    /// Reject instructions with no binding evidence before inspecting names.
    internal var hasABIBindingEvidence: Bool {
        factBox?.facts.namedABIContract == true || factBox?.facts.arcIdentityContract == true
    }
    /// `facts.exit`.
    public var exit: Exit? { factBox?.facts.exit }
    /// `facts.binding`.
    public var binding: Binding? { factBox?.facts.binding }
    /// `facts.thenThrows`.
    public var thenThrows: Bool { factBox?.facts.thenThrows ?? false }
    /// `facts.statement`.
    public var statement: Statement? { factBox?.facts.statement }
    var callBeforeReturn: String? { factBox?.facts.callBeforeReturn }
    /// `facts.awaitBinding`.
    public var awaitBinding: String? { factBox?.facts.awaitBinding }
    /// `facts.indirectJumpTarget`.
    public var indirectJumpTarget: String? { factBox?.facts.indirectJumpTarget }
    /// `facts.functionValueTarget`.
    public var functionValueTarget: String? { factBox?.facts.functionValueTarget }
    /// `facts.condition`.
    public var condition: String? { factBox?.facts.condition }
    /// `facts.loopUpdates`.
    public var loopUpdates: [String] { factBox?.facts.loopUpdates ?? [] }
    /// `facts.loopInitializations`.
    public var loopInitializations: [String] { factBox?.facts.loopInitializations ?? [] }
    /// `facts.loopEntryDeclarations`.
    public var loopEntryDeclarations: [String] { factBox?.facts.loopEntryDeclarations ?? [] }
    /// `facts.fieldRead`.
    public var fieldRead: String? { factBox?.facts.fieldRead }
    /// `facts.isSelfDispatch`.
    public var isSelfDispatch: Bool { factBox?.facts.isSelfDispatch ?? false }
    /// `facts.isDirectObjCMethod`.
    public var isDirectObjCMethod: Bool { factBox?.facts.isDirectObjCMethod ?? false }

    /// What enrichment proved about an instruction. Each fact names the
    /// note that spells it.
    public struct Facts: Sendable, Equatable {
        /// For an exit: what it does (`return …`, `throw …`,
        /// `swift-exit=…`). Nil for anything that is not an exit.
        public var exit: Exit?
        /// A tail call still executes when its typed result must decline.
        /// Spelled beside `call-before-return: …`, before the normal exit.
        var callBeforeReturn: String? = nil
        /// For a call whose result is named once rather than spelled at
        /// every use: the name and the call as it is spelled (`let r0 = …`).
        public var binding: Binding?
        /// A path throws right after this instruction: a throw merged into
        /// the shared epilogue, so the statement is followed by `throw ?`
        /// (`then throw ?`).
        public var thenThrows: Bool
        /// With `thenThrows`: the error that path throws, where it is
        /// proven (`then throw M.E.b`). Nil renders `?`.
        public var thrownValue: String?
        /// A statement this instruction performs that is not a call, an exit
        /// or a binding: an assignment to self's storage, `self = …`, a
        /// yield or an executor hop. The note is the statement.
        public var statement: Statement?
        /// For a suspension's tail call (`await=…`): the name its result is
        /// read under in the resume funclet, empty when that is not proven.
        /// Nil for a call that is not a suspension.
        public var awaitBinding: String?
        /// For a `br` through a register to no known function (`jump=…`):
        /// the rendered target, `?` when not proven.
        public var indirectJumpTarget: String?
        /// For a `blr` through a function value another call returned
        /// (`through=…`): that call, rendered. Set only when the register
        /// called is the call's code word and x20 its context word.
        public var functionValueTarget: String?
        /// For a conditional branch whose comparison the tracer rebuilt with
        /// real operands: that comparison, rendered (`cond: …`).
        public var condition: String?
        /// For a loop header's branch: the proven induction updates, in the
        /// order the back edge runs them (`loop-update: a | b`).
        public var loopUpdates: [String]
        /// For a loop header's branch: the induction variables' declarations
        /// (`loop-init: a | b`).
        public var loopInitializations: [String]
        /// For the last instruction before a loop it enters: that loop's
        /// induction variables' declarations, for the flat views
        /// (`loop-entry: a | b`).
        public var loopEntryDeclarations: [String] = []
        /// For a read of a field of self: the field's path (`self.x`).
        public var fieldRead: String?
        /// For a call whose struct result is one integer field in x0: the
        /// field's path (`u`, `i.u`). x0 after the call is that field of
        /// the result, never the call itself.
        public var resultField: String?
        /// For a call through self's own vtable slot (`dispatch=self`): an
        /// override in a subclass runs instead when self is one.
        public var isSelfDispatch: Bool
        /// For a call to a direct Objective-C method (`objc-direct`): it takes
        /// no `_cmd`, so its keyword arguments start at x1.
        public var isDirectObjCMethod: Bool = false
        /// The successor this conditional branch reaches only with a
        /// proven error in x21, where that successor is an exit other paths
        /// share: the edge is a throw, and the block it enters is not.
        public var errorEdge: UInt64?
        /// For a call through a protocol witness table (`<requirement>
        /// witness for A`): the requirement's printed signature, which
        /// gives the call its parameters. The note is the callee's name.
        public var witnessRequirement: String?
        /// The site was a `bl` or `b` to an outlined fragment, and is now
        /// what the fragment does there (`inlined …`). The call graph reads
        /// the site as the call or branch to the fragment it is in the binary.
        public var inlinedFragment: InlinedFragment? = nil
        /// A call named for the value or protocol witness it calls through
        /// a table of a type the binary does not fix (`destroy value witness
        /// for A`): an operation, not an address. Its target may be any
        /// conforming type's witness, in this image or another, so the call
        /// graph counts it unresolved, not as an import.
        public var isWitnessDispatch: Bool = false
        /// The exact call target was resolved to an ARC entry point in its
        /// runtime image. A matching symbol spelling alone proves no contract.
        public var arcIdentityContract: Bool = false
        /// The exact target has a known ABI without a Swift error result.
        /// This is not a source arity, result-bank or general effect proof.
        var nonThrowingABIContract: Bool = false
        /// Exact symbol/provider binding for a supported ABI. Consumers still
        /// need a declaration before claiming parameters, results or effects.
        var namedABIContract: Bool = false
        /// The exact target is a runtime entry point whose declaration says
        /// it never returns (`SwiftRuntimeSignatures.neverReturns`), bound to
        /// its own provider. Nothing follows such a call: no fall-through
        /// edge, result or later effect. A matching spelling alone, or a
        /// function that merely returns nothing, proves none of that.
        var neverReturns: Bool = false
        /// The exact in-image body preserves x21, including every outgoing
        /// transfer. No source ABI, arity or memory contract is implied.
        var bodyPreservesSwiftError: Bool = false
        /// The exact target body matches a load-only boxed-existential
        /// projection. Its spelling or provider supplies no memory proof.
        var bodyProjectsBoxedExistential: Bool = false

        public init(
            exit: Exit? = nil,
            binding: Binding? = nil,
            thenThrows: Bool = false,
            statement: Statement? = nil,
            awaitBinding: String? = nil,
            indirectJumpTarget: String? = nil,
            condition: String? = nil,
            loopUpdates: [String] = [],
            loopInitializations: [String] = [],
            fieldRead: String? = nil,
            isSelfDispatch: Bool = false,
            witnessRequirement: String? = nil
        ) {
            self.witnessRequirement = witnessRequirement
            self.exit = exit
            self.binding = binding
            self.thenThrows = thenThrows
            self.statement = statement
            self.awaitBinding = awaitBinding
            self.indirectJumpTarget = indirectJumpTarget
            self.condition = condition
            self.loopUpdates = loopUpdates
            self.loopInitializations = loopInitializations
            self.fieldRead = fieldRead
            self.isSelfDispatch = isSelfDispatch
        }
    }

    /// Where an inlined site's instruction came from (`Facts.inlinedFragment`).
    public struct InlinedFragment: Sendable, Equatable {
        /// The fragment's start: the site's branch target in the binary.
        public let address: UInt64
        /// The site was a `bl`; otherwise a `b`.
        public let reachedByCall: Bool
    }

    /// `facts.inlinedFragment`.
    public var inlinedFragment: InlinedFragment? { factBox?.facts.inlinedFragment }

    private final class FactBox: Sendable {
        let facts: Facts
        init(_ facts: Facts) { self.facts = facts }
    }

    /// A statement an instruction performs that is not a call.
    public enum Statement: Sendable, Equatable {
        /// An assignment to self's storage: a store to a field (`self.x = v`,
        /// `self.x += v`, `self->_x = v`, `(self->_a, self->_b) = (…)`), a
        /// call to one of self's own setters, or an Objective-C property
        /// helper's ivar write. Spelled whole.
        case assignment(String)
        /// An Objective-C initializer's `self = …`: the call to super.
        case selfInitialization(String)
        /// A `_modify` accessor's yield of its storage (`&self.x`).
        case yield(String)
        /// An executor hop, naming the executor (`MainActor`, `generic`, `?`).
        case executorHop(String)

        /// The annotation note, and the statement.
        public var text: String {
            switch self {
            case .assignment(let assignment): assignment
            case .selfInitialization(let call): "self = \(call)"
            case .yield(let storage): "yield \(storage)"
            case .executorHop(let executor): "await hop_to_executor(\(executor))"
            }
        }
    }

    /// How a path ends. A `ret` that no rule classifies has no exit.
    public enum Exit: Sendable, Equatable {
        /// A return. The value is rendered, `?` when not proven; nil for a
        /// throwing function's exit proven normal with no value to print.
        case normal(String?)
        /// A throw of the rendered error, `?` when not proven.
        case `throw`(String)
        /// A throwing function's exit proven neither a return nor a throw.
        case unclassified
        /// A `ret` of a function no signature describes and no caller proves
        /// returns a value: what x0 holds there, rendered as a comment. It is
        /// the result if the function has one, which nothing proves. A bare
        /// `return` read as void, and a C function returning 42 said nothing.
        case unprovenResult(String)
        /// A throwing function's exit that hands on a throwing call's
        /// outcome, its error in x21 or the rendered value of its result:
        /// `return try value`.
        case forwarded(String)

        /// The annotation note that carries this exit.
        public var note: String {
            switch self {
            case .normal(let value?): "return \(value)"
            case .normal(nil): DisassembledFunction.normalSwiftExitNote
            case .throw(let error): "throw \(error)"
            case .unclassified: DisassembledFunction.unresolvedSwiftExitNote
            case .forwarded(let value): "return try \(value)"
            case .unprovenResult(let value): "return // x0 = \(value)"
            }
        }

        /// The exit an instruction carries when it noted `noted`, in order:
        /// the first, unless a throwing function's verdict on the exit was
        /// noted, which renderers read ahead of any other note.
        static func carried(from noted: [Exit]) -> Exit? {
            noted.first { $0 == .unclassified } ?? noted.first { $0 == .normal(nil) } ?? noted.first
        }

        /// The source statement for this exit.
        public var statement: String {
            switch self {
            case .normal(let value?): "return \(value)"
            case .normal(nil): "return"
            case .throw(let error): "throw \(error)"
            case .unclassified: DisassembledFunction.unresolvedSwiftExitStatement
            case .forwarded(let value): "return try \(value)"
            case .unprovenResult(let value): "return // x0 = \(value)"
            }
        }
    }

    /// A call's result bound to a name.
    public struct Binding: Sendable, Equatable {
        /// The name every use reads (`r0`).
        public let name: String
        /// The call, spelled once.
        public let expression: String

        public init(name: String, expression: String) {
            self.name = name
            self.expression = expression
        }

        /// The annotation note, and the statement: `let r0 = …`.
        public var statement: String { "let \(name) = \(expression)" }
    }

    /// Where a new instruction's `callee` comes from.
    public enum CalleeFact: Sendable {
        /// Named from this instruction's text and annotation: where the
        /// target is named.
        case derived
        /// Carried from the instruction being rebuilt.
        case kept(String?)
    }

    public init(
        address: UInt64,
        text: String,
        annotation: String? = nil,
        controlFlow: ControlFlow? = nil,
        branchTarget: UInt64? = nil,
        callArguments: [String]? = nil,
        callSelf: String? = nil,
        resultConsumed: Bool = false,
        sourceType: String? = nil,
        detail: StructuredInsn? = nil,
        calleeDisplayName: String? = nil,
        callee: CalleeFact = .derived,
        facts: Facts = Facts()
    ) {
        self.address = address
        self.text = text
        self.annotation = annotation
        self.controlFlow = controlFlow
        self.branchTarget = branchTarget
        self.callArguments = callArguments
        self.callSelf = callSelf
        self.resultConsumed = resultConsumed
        self.sourceType = sourceType
        self.detail = detail
        self.calleeDisplayName = calleeDisplayName
        self.factBox = facts == Facts() ? nil : FactBox(facts)
        switch callee {
        case .kept(let name):
            self.callee = name
        case .derived:
            self.callee = controlFlow == .call || controlFlow == .branch
                ? DisassembledFunction.parsedCalleeName(text: text, annotation: annotation) : nil
        }
    }
}

/// How a function's name/boundary was recovered — useful context, especially
/// for stripped binaries.
public enum RecoverySource: String, Sendable {
    /// Named by a symbol-table label emitted by the disassembler.
    case symbol
    /// Named from Swift `__swift5_*` metadata (survives stripping).
    case metadata
    /// Named because its whole body is a helper IRGen emits with a fixed
    /// shape (`recognizedHelperNames`).
    case helperShape = "helper-shape"
    /// Named from an Objective-C class/category method record (survives
    /// stripping and carries selector, type encoding, and IMP).
    case objcMetadata = "objc-metadata"
    /// Boundary known (`BoundaryEvidence` says from what) but no name —
    /// synthesized `sub_<addr>`.
    case address
    /// Boundary known, but the symbol table lists two or more *distinct* symbols
    /// at this address. The release linker's identical-code-folding pass merged
    /// several unrelated declarations onto one instruction stream, and nothing in
    /// their mangled names records the merge — so no single symbol can be
    /// attributed. Rendered `sub_<addr>` with the candidates listed, never guessed.
    case foldedSymbols = "folded-symbols"
    /// Boundary known and no symbol, but the address is a
    /// resume funclet of an async function: it is stored as a resume pointer by
    /// that function's chain, so it is titled after its parent
    /// (`resume #N of <parent>`). See `AsyncFuncletIndex`.
    case asyncFunclet = "async-funclet"
}

/// What marks a nameless function's first address.
public enum BoundaryEvidence: Sendable {
    case functionStarts
    /// Nothing does: decoding began here, at the start of a code section or
    /// of a span. A stripped image with no LC_FUNCTION_STARTS can have one
    /// such function hold every body up to the next symbol.
    case decodeStart

    var note: String {
        switch self {
        case .functionStarts: "boundary from LC_FUNCTION_STARTS"
        case .decodeStart: "no recorded boundary: decoding began here"
        }
    }
}

/// A contiguous function body recovered from `__text`.
public struct DisassembledFunction: Sendable {
    /// Raw symbol/label (e.g. `_$s6sample3runyyF`) or a synthesized `sub_<addr>`.
    public let symbol: String
    /// Demangled, readable name, if recoverable.
    public let demangledName: String?
    /// Canonical identity/signature retained independently of display options.
    /// Nil for legacy/manual constructions; those use demangledName as before.
    public let semanticName: String?
    /// Virtual address of the first instruction.
    public let startAddress: UInt64
    public let instructions: [Instruction]
    /// Where the name/boundary came from.
    public let source: RecoverySource
    /// Objective-C owner/selector/signature when this entry point is an IMP.
    public let objcMethod: ObjCMethodBinding?
    /// When `source == .foldedSymbols`: the distinct symbol names (raw, sorted)
    /// the symbol table places at this address, listed instead of one being
    /// picked. Nil for every other source.
    public let foldedCandidates: [String]?
    /// This function's place in an async function's funclet chain, when it is
    /// an async entry or resume funclet. Nil for a synchronous function.
    public let asyncFunclet: AsyncFuncletInfo?
    /// Recovered jump tables: `br` address → the target of each case, in case
    /// order (`JumpTables`). Empty when none was proven.
    public let switchTargets: [UInt64: [UInt64]]
    /// What marks the start of a function no name marks.
    public let boundary: BoundaryEvidence
    /// The final analysis graph, when this function came through enrichment.
    /// It stores only topology; instruction payloads always come from `instructions`.
    private let retainedCFG: FunctionCFG?
    /// Its callers prove it returns one integer word in x0, though no
    /// signature says so (`CalleeRegisterSummary.callerProvenResults`). Set by
    /// analysis; every rebuild carries it.
    var callerProvenResult = false

    /// Legacy/manual functions safely recover their graph on demand without
    /// changing the public initializer or introducing mutable shared storage.
    var controlFlowGraph: FunctionCFG { retainedCFG ?? FunctionCFG(self) }

    public init(
        symbol: String,
        demangledName: String?,
        startAddress: UInt64,
        instructions: [Instruction],
        source: RecoverySource,
        objcMethod: ObjCMethodBinding? = nil,
        foldedCandidates: [String]? = nil,
        asyncFunclet: AsyncFuncletInfo? = nil,
        switchTargets: [UInt64: [UInt64]] = [:],
        semanticName: String? = nil,
        boundary: BoundaryEvidence = .functionStarts
    ) {
        self.init(
            symbol: symbol, demangledName: demangledName, startAddress: startAddress,
            instructions: instructions, source: source, objcMethod: objcMethod,
            foldedCandidates: foldedCandidates, asyncFunclet: asyncFunclet,
            switchTargets: switchTargets, semanticName: semanticName, boundary: boundary, retainedCFG: nil
        )
    }

    private init(
        symbol: String, demangledName: String?, startAddress: UInt64,
        instructions: [Instruction], source: RecoverySource,
        objcMethod: ObjCMethodBinding?, foldedCandidates: [String]?,
        asyncFunclet: AsyncFuncletInfo?, switchTargets: [UInt64: [UInt64]],
        semanticName: String?, boundary: BoundaryEvidence, retainedCFG: FunctionCFG?
    ) {
        self.boundary = boundary
        self.symbol = symbol
        self.demangledName = demangledName
        self.semanticName = semanticName
        self.startAddress = startAddress
        self.instructions = instructions
        self.source = source
        self.objcMethod = objcMethod
        self.foldedCandidates = foldedCandidates
        self.asyncFunclet = asyncFunclet
        self.switchTargets = switchTargets
        self.retainedCFG = retainedCFG
    }

    /// Replacing machine instructions invalidates the retained topology, even
    /// at the same count. Every other function field is carried over.
    func replacingInstructions(_ instructions: [Instruction]) -> DisassembledFunction {
        replacingInstructions(instructions, foldedCandidates: foldedCandidates)
    }

    func replacingInstructions(_ instructions: [Instruction], foldedCandidates: [String]?) -> DisassembledFunction {
        var result = DisassembledFunction(
            symbol: symbol, demangledName: demangledName, startAddress: startAddress,
            instructions: instructions, source: source, objcMethod: objcMethod,
            foldedCandidates: foldedCandidates, asyncFunclet: asyncFunclet,
            switchTargets: switchTargets, semanticName: semanticName, boundary: boundary
        )
        result.callerProvenResult = callerProvenResult
        return result
    }

    /// A payload-only rebuild: addresses, order, control flow, branch targets,
    /// trap classification and switch cases must remain unchanged. The graph
    /// owns no instruction copies, so its views read the new payloads.
    func replacingInstructionPayload(_ instructions: [Instruction]) -> DisassembledFunction {
        var result = DisassembledFunction(
            symbol: symbol, demangledName: demangledName, startAddress: startAddress,
            instructions: instructions, source: source, objcMethod: objcMethod,
            foldedCandidates: foldedCandidates, asyncFunclet: asyncFunclet,
            switchTargets: switchTargets, semanticName: semanticName, boundary: boundary, retainedCFG: retainedCFG
        )
        result.callerProvenResult = callerProvenResult
        retainedCFG?.observeUse(of: result, consumer: "instruction-payload-copy")
        return result
    }

    /// Attach a graph proven for this exact final instruction topology.
    func retainingCFG(_ cfg: FunctionCFG) -> DisassembledFunction {
        cfg.observeUse(of: self, consumer: "final-cfg-attachment")
        var result = DisassembledFunction(
            symbol: symbol, demangledName: demangledName, startAddress: startAddress,
            instructions: instructions, source: source, objcMethod: objcMethod,
            foldedCandidates: foldedCandidates, asyncFunclet: asyncFunclet,
            switchTargets: switchTargets, semanticName: semanticName, boundary: boundary, retainedCFG: cfg
        )
        result.callerProvenResult = callerProvenResult
        return result
    }

    /// The same function with its recovered jump tables attached.
    func attachingSwitchTargets(_ tables: [UInt64: [UInt64]]) -> DisassembledFunction {
        var result = DisassembledFunction(
            symbol: symbol, demangledName: demangledName, startAddress: startAddress,
            instructions: instructions, source: source, objcMethod: objcMethod,
            foldedCandidates: foldedCandidates, asyncFunclet: asyncFunclet,
            switchTargets: tables, semanticName: semanticName, boundary: boundary
        )
        result.callerProvenResult = callerProvenResult
        return result
    }

    /// The same function with the async-funclet grouping attached and, for a
    /// nameless resume funclet, titled after its parent. A symbol- or
    /// metadata-named funclet keeps its proven name; only the grouping is added.
    func attachingAsyncFunclet(_ info: AsyncFuncletInfo) -> DisassembledFunction {
        let title: String? = if source == .address, !info.isEntry, let parentName = info.parentName {
            "resume #\(info.ordinal) of \(parentName)"
        } else {
            nil
        }
        return DisassembledFunction(
            symbol: symbol,
            demangledName: title ?? demangledName,
            startAddress: startAddress, instructions: instructions,
            source: title == nil ? source : .asyncFunclet, objcMethod: objcMethod,
            foldedCandidates: foldedCandidates, asyncFunclet: info,
            switchTargets: switchTargets, semanticName: semanticName, boundary: boundary, retainedCFG: retainedCFG
        )
    }

    /// The comment line placing this function in its async funclet chain, for
    /// every renderer. Nil for a synchronous function.
    func asyncHeaderLine() -> String? {
        guard let info = asyncFunclet else { return nil }
        func hex(_ a: UInt64) -> String { "0x" + String(a, radix: 16) }
        if info.isEntry {
            let resumes = info.chain.dropFirst()
            if resumes.isEmpty { return "// async function: no suspension point" }
            let list = resumes.enumerated().map { "resume #\($0.offset + 1) @\(hex($0.element))" }
            return "// async function: \(resumes.count) resume funclet(s): \(list.joined(separator: ", "))"
        }
        guard let parent = info.parent else {
            let kind = info.kind.map { " (\($0.rawValue))" } ?? ""
            if !info.sharedBy.isEmpty {
                let owners = info.sharedBy.map { "@" + hex($0) }.joined(separator: ", ")
                return "// async resume funclet\(kind) shared by \(info.sharedBy.count) async functions "
                    + "(\(owners)); it has no single parent"
            }
            return "// async resume funclet\(kind); its parent async function was not recovered"
        }
        let entered: String
        if let predecessor = info.predecessor {
            let from = hex(predecessor)
            entered = switch info.kind {
            case .awaitReturn: "entered when the await in \(from) returns"
            case .continuation:
                info.resumedBy.map { "entered when \($0) in \(from) resumes it" }
                    ?? "entered after the executor hop in \(from)"
            case .unknown, nil: "entered from \(from); how is not recovered"
            }
        } else {
            // Several suspensions of this chain continue here (a loop).
            entered = switch info.kind {
            case .awaitReturn: "entered when one of several awaits returns"
            case .continuation: "entered after one of several executor hops"
            case .unknown, nil: "entered from several suspensions; how is not recovered"
            }
        }
        return "// resume #\(info.ordinal) of the async function @\(hex(parent)): \(entered)"
    }

    /// The name to show: demangled if available, else the raw symbol.
    public var displayName: String { demangledName ?? symbol }
    var analysisName: String? { semanticName ?? demangledName }
    /// What the mangled clauses of this function's symbol prove.
    var specializationClause: SpecializationClause {
        analysisName.map { Self.specializationClause(symbol: symbol, printedName: $0) } ?? .absent
    }
    /// The name this function's own registers follow, which is what numbers
    /// its parameters: a proven specialization's real signature, or the name.
    /// Every query that indexes a parameter reads this: seeded from the real
    /// list, `fl<Int8>(A.Type, Swift.Double, Swift.Int)`'s `arg1` is the Int,
    /// and its printed list calls that a Double.
    var layoutName: String? {
        if case .proven(let layout) = specializationClause { return layout.signature }
        return analysisName
    }
    var analysisDisplayName: String { analysisName ?? symbol }

    /// Render this function as annotated assembly text.
    /// The body of a function boundary with no instruction in its span: a
    /// table in `__text` that LC_FUNCTION_STARTS marks (AGXMetalG15G_B0's
    /// 2,596 bytes at 0x24ae4e7a4). Dropped, it read as no function at all;
    /// as an empty body, as a leaf with no calls.
    static let noDecodedInstructionNote =
        "// no instruction decodes here: the image marks a function, but its bytes are not code"

    /// The symbols a folded address declines to choose between, as comment
    /// lines; empty for any other function. Every view prints them: without
    /// them `sub_ba0` reads as a function no symbol names, when the image
    /// names it twice.
    func foldedSymbolNote(indent: String) -> [String] {
        guard source == .foldedSymbols, let foldedCandidates else { return [] }
        let address = String(startAddress, radix: 16)
        return ["\(indent)// \(foldedCandidates.count) symbols folded onto 0x\(address) by identical code folding; none can be attributed"]
            + foldedCandidates.map { "\(indent)//   \($0)" }
    }

    public func render() -> String {
        var lines: [String] = []
        lines.append("\(displayName):")
        let tag: String = switch source {
        case .metadata: "  [recovered from Swift metadata]"
        case .helperShape: "  [recognized by its body: a helper IRGen emits]"
        case .objcMetadata: "  [recovered from Objective-C metadata]"
        case .asyncFunclet: "  [titled from its async parent; \(boundary.note)]"
        case .symbol, .address, .foldedSymbols: ""
        }
        if let objcMethod {
            lines.append("  // \(objcMethod.signature)  @ 0x\(String(startAddress, radix: 16))\(tag)")
            if source == .symbol { lines.append("  // \(symbol)") }
        } else if demangledName != nil {
            lines.append("  // \(symbol)  @ 0x\(String(startAddress, radix: 16))\(tag)")
        } else if source == .foldedSymbols, foldedCandidates != nil {
            lines += foldedSymbolNote(indent: "  ")
        } else if source == .address {
            lines.append("  // unnamed function  @ 0x\(String(startAddress, radix: 16))  [\(boundary.note)]")
        }
        if source != .foldedSymbols, foldedCandidates != nil {
            lines.append("  // a body this short can be shared after strip: references to 0x\(String(startAddress, radix: 16)) decline this name")
        }
        if let asyncLine = asyncHeaderLine() { lines.append("  \(asyncLine)") }
        if instructions.isEmpty { lines.append("  \(Self.noDecodedInstructionNote)") }
        for insn in instructions {
            let addr = String(insn.address, radix: 16)
            var line = "  \(addr):  \(insn.text)"
            var annotation = insn.annotation
            if let display = insn.calleeDisplayName, let semantic = Self.calleeName(of: insn),
               let range = annotation?.range(of: semantic) {
                annotation?.replaceSubrange(range, with: display)
            }
            if let annotation, !insn.text.contains(annotation) {
                line += "  ; \(annotation)"
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }
}

/// Disassembles a Mach-O's `__text` to ARM64 using `llvm-objdump`, then
/// re-segments the flat instruction stream into functions using
/// `LC_FUNCTION_STARTS` (which survives stripping) and names them from the
/// symbol table or, failing that, Swift metadata.
public struct Disassembler: Sendable {
    // Immutable per instance: the demangle cache keys on the symbol alone, which
    // is only sound because the preset it demangles under cannot change under it.
    public let preset: DemanglePreset
    /// Memoizes `demangle` for the lifetime of this instance (one run).
    let demangleCache = DemangleCache()
    /// Memoizes what each callee name proves to the tracer, for one run.
    let callFactsCache = ValueTracer.CallFactsCache()
    /// Memoizes each image's code sections, for one run.
    let codeSectionCache = CodeSection.Cache()
    /// Memoizes each image's Go function table, for one run.
    let goFunctionCache = GoFunctionTable.Cache()
    /// Memoizes each image's LC_FUNCTION_STARTS as a set, for one run.
    let boundaryCache = BoundaryCache()

    public init(preset: DemanglePreset = .default) {
        self.preset = preset
    }

    public enum DisassembleError: Error, CustomStringConvertible {
        case toolFailed(String)
        /// The tool succeeded and produced output, but nothing in it parsed as an
        /// instruction — while the binary's own `LC_FUNCTION_STARTS` says it has
        /// functions. An empty result is only trustworthy when an independent
        /// source agrees the binary is empty; here one does not, so this is an
        /// analysis failure and must be reported as one rather than returned as
        /// "no functions".
        /// `toolReport` is llvm-objdump's own complaint about the input
        /// (`section data ends, _add lies outside valid range`), when it made
        /// one: then the input is damaged, and the parser is not at fault.
        case parsedNothing(lines: Int, knownStarts: Int, toolReport: String? = nil)
        /// The image's code is not arm64: the decoder would read its bytes as
        /// ARM64 anyway and fabricate instructions, so nothing decodes them.
        case unsupportedArchitecture(String)
        public var description: String {
            switch self {
            case .unsupportedArchitecture(let architecture):
                return """
                    \(architecture) code cannot be analyzed: swiftdc decodes arm64 only. `dump`, `interface`, \
                    `layout` and `objc` read this image's metadata, and plain `disasm` on a file prints \
                    llvm-objdump's text.
                    """
            case .toolFailed(let m): return "llvm-objdump failed: \(m)"
            case .parsedNothing(let lines, let starts, let report?):
                return """
                    llvm-objdump could not disassemble this image (\(lines) lines, no instruction), \
                    though LC_FUNCTION_STARTS lists \(starts) function(s), and it reported: \(report). \
                    The input looks damaged; `disasm --structured` and `--pseudo` decode it without llvm-objdump.
                    """
            case .parsedNothing(let lines, let starts, nil):
                return """
                    disassembly parse failed: llvm-objdump produced \(lines) lines but no \
                    instruction was recognised, while LC_FUNCTION_STARTS lists \(starts) \
                    function(s). This is a parser defect, not an empty binary.
                    """
            }
        }
    }

    /// Whether the decoder can read this image's code. Exactly arm64: x86_64
    /// bytes decoded as ARM64 printed `mem0[x2 + 0x4a] = ?` for `pushq %rbp`
    /// and exit 0, and arm64_32 decodes but has 32-bit pointers, which every
    /// analysis behind the decoder assumes are 64.
    public static func decodesCode(of machO: MachOFile) -> Bool {
        machO.header.cpu.type == .arm64
    }

    /// Fails on an image whose code cannot be decoded. Every command that
    /// reads code calls this: the non-throwing entry points decline to an
    /// empty result (`codeSections`), and a refusal must not read as one.
    public static func requireDecodableCode(_ machO: MachOFile) throws {
        guard decodesCode(of: machO) else {
            throw DisassembleError.unsupportedArchitecture(BinaryLoader.archName(machO))
        }
    }

    /// llvm-objdump's own text for a file, which decodes the slice's real
    /// architecture. Nothing here goes through the ARM64 decoder, so it
    /// carries no analysis.
    public func objdumpListing(path: String, architecture: String? = nil) throws -> String {
        var args = ["-d", "--macho", "--no-show-raw-insn"]
        if let architecture { args += ["--arch", architecture] }
        let result = try Shell.xcrun("llvm-objdump", args + [path])
        guard result.status == 0 else {
            throw DisassembleError.toolFailed(result.stderr.isEmpty ? result.stdout : result.stderr)
        }
        return result.stdout
    }

    /// Disassemble the binary at `path`. For fat binaries pass `architecture`.
    /// `functionFilter`, if given, keeps only functions whose raw symbol or
    /// demangled name contains it (case-insensitive).
    public func disassemble(
        path: String,
        architecture: String? = nil,
        functionFilter: String? = nil
    ) async throws -> [DisassembledFunction] {
        let machO = try BinaryLoader.load(path: path, architecture: architecture)
        try Self.requireDecodableCode(machO)

        // Filtered: decode in-process with Capstone (only the matched functions'
        // ranges). `llvm-objdump` re-parses the whole binary on every invocation
        // and `--start/--stop-address` only bounds *decoding*, not parsing — so on
        // a large binary a filtered objdump run costs the same as a full one. The
        // in-process path reads just the matched bytes. Its instruction text is
        // Capstone's rather than objdump's, but the structure is identical.
        if let filter = functionFilter, !filter.isEmpty {
            return await disassemble(machO: machO, functionFilter: filter)
        }

        // Unfiltered: one full objdump pass (its text is the default file listing).
        // Every architecture extension, as Capstone decodes: with no CPU or
        // features a plain arm64 slice decodes as ARMv8.0, and the LSE and
        // RCpc atomics clang emits by default printed as `.long` data (17
        // instructions in GoodLinks) under Capstone's operands.
        var args = ["-d", "--macho", "--no-show-raw-insn", "--mattr=+all"]
        if let architecture {
            args += ["--arch", architecture]
        }
        // `-d --macho` always lists `__text`; a named section is appended
        // after it, so instructions are sorted back into address order below.
        for section in codeSections(in: machO) where section.name != "__text" {
            args.append("--section=\(section.segment),\(section.name)")
        }
        args.append(path)

        // Flat instruction stream + objdump's symbol labels, enriched with
        // Capstone's control-flow class + branch target (data objdump doesn't show).
        var (instructions, labelByAddress) = try objdumpInstructions(args, machO: machO)
        if instructions.isEmpty { return [] }
        attachCapstoneControlFlow(to: &instructions, in: machO)

        return await assemble(
            instructions: instructions,
            labelByAddress: labelByAddress,
            in: machO,
            functionFilter: nil,
            decodedWholeImage: true
        )
    }

    /// Disassemble a `MachOFile` fully in-process with Capstone — no
    /// `llvm-objdump` subprocess, so it works on images that have no standalone
    /// file on disk (dyld shared-cache frameworks). Boundaries come from
    /// `LC_FUNCTION_STARTS`, names from Swift metadata, and adrp/call operand
    /// targets are resolved against recovered function/descriptor addresses.
    public func disassemble(
        machO: MachOFile,
        functionFilter: String? = nil
    ) async -> [DisassembledFunction] {
        // Filtering needs ObjC names before decoding; carry the same index into
        // assembly so large class graphs are parsed once, not twice.
        let objcIndex = ObjCMetadataIndex.build(in: machO)
        // Filtered: decode only the matched functions' ranges of __text.
        let instructions: [Instruction]
        // A matched range whose bytes are not code: shown, not "no match".
        var undecodedStarts: [UInt64] = []
        if let filter = functionFilter, !filter.isEmpty {
            let ranges = await matchedRanges(filter: filter, in: machO, objcIndex: objcIndex)
            guard !ranges.isEmpty else { return [] }
            let decodedRanges = ranges.map { capstoneInstructions(in: machO, span: $0) }
            undecodedStarts = zip(ranges, decodedRanges).filter { $0.1.isEmpty }.map(\.0.start)
            let matched = decodedRanges.flatMap { $0 }
            // The matched functions' direct callees are decoded too (one level),
            // because a caller's analysis consults each callee's body for whether
            // it returns through x8 (`PerFunctionContext.indirectResultUses`).
            // Without them a filtered run would see fewer facts than the whole-
            // binary run and render the same function differently.
            let callees = calleeRanges(of: matched, excluding: ranges, in: machO, objcIndex: objcIndex)
            instructions = (matched + callees.flatMap { capstoneInstructions(in: machO, span: $0) })
                .sorted { $0.address < $1.address }
        } else {
            instructions = capstoneInstructions(in: machO, span: nil)
        }
        let labels = symbolLabels(in: machO)
        let undecoded = undecodedStarts.map {
            makeFunction(start: $0, instructions: [], labelByAddress: labels, foldedByAddress: [:],
                         metadataNames: [:], objcIndex: objcIndex, in: machO)
        }
        guard !instructions.isEmpty else { return undecoded }
        let functions = await assemble(
            instructions: instructions,
            labelByAddress: labels,
            in: machO,
            functionFilter: functionFilter,
            objcIndex: objcIndex,
            decodedWholeImage: (functionFilter ?? "").isEmpty
        )
        guard !undecoded.isEmpty else { return functions }
        return (functions + undecoded).sorted { $0.startAddress < $1.startAddress }
    }

    /// Render every function of a cache image **streaming** — decode, analyse,
    /// render, and release one function at a time, never holding the whole
    /// image's instructions. This is the memory fix for the whole-image path:
    /// the array `disassemble(machO:)` holds all decoded instructions at once
    /// (the measured peak), whereas this bounds resident memory to roughly one
    /// function plus the cross-function name index.
    ///
    /// Output is identical to mapping `render` over `disassemble(machO:)` because
    /// it reuses the same building blocks: boundaries are instruction-aligned, so
    /// the spans between sorted boundaries are exactly the functions `segment`
    /// would cut, and each is named by the same `makeFunction` and analysed by
    /// the same `analyzeFunction`.
    ///
    /// Returns the rendered blocks in address order. Only for the unfiltered
    /// whole-image case; callers wanting the `[DisassembledFunction]` array (JSON,
    /// xrefs, analyze) keep using `disassemble(machO:)`.
    public func disassembleStreamingRender(
        machO: MachOFile, render: (DisassembledFunction) -> String,
        progress: ((_ done: Int, _ total: Int) -> Void)? = nil
    ) async -> [String] {
        await disassembleStreaming(machO: machO, transform: render, progress: progress)
    }

    /// Every function of the image, analysed one at a time and handed to
    /// `transform` before the next is decoded; what `transform` returns is all
    /// that stays resident. `disassembleStreamingRender` keeps the rendered
    /// text; the call graph keeps only call sites.
    public func disassembleStreaming<T>(
        machO: MachOFile, transform: (DisassembledFunction) -> T,
        progress: ((_ done: Int, _ total: Int) -> Void)? = nil
    ) async -> [T] {
        Probe.image(machO)
        warnOfUnreliableBoundaries(in: machO)
        let objcIndex = ObjCMetadataIndex.build(in: machO)
        var labelByAddress = symbolLabels(in: machO)
        var foldedByAddress = foldedSymbolAddresses(in: machO)
        let candidateGoData = goFunctions(in: machO)?.dataSpans ?? [:]
        let sections = codeSections(in: machO)
        guard !sections.isEmpty else { return [] }

        var boundarySet = Set(functionStarts(of: machO))
        boundarySet.formUnion(labelByAddress.keys)
        boundarySet.formUnion(objcIndex.addresses)
        // `segment` starts the first function at the first decoded instruction
        // of each section, even when that address is not itself a boundary.
        boundarySet.formUnion(sections.map(\.range.lowerBound))
        let boundaries = boundarySet.filter { CodeSection.containing($0, in: sections) != nil }.sorted()
        guard !boundaries.isEmpty else { return [] }
        let (goData, callableStarts) = Self.streamingGoBoundaries(boundaries, dataSpans: candidateGoData)
        Self.applyGoDataLabels(goData, labels: &labelByAddress, folded: &foldedByAddress)

        // Metadata names, on the same gate `assemble`/`matchedRanges` use.
        let unlabeled = Set(boundaries).subtracting(labelByAddress.keys)
        var metadataNames: [UInt64: String] = [:]
        if Double(unlabeled.count) > Double(max(boundaries.count, 1)) * 0.25 {
            let metadata = MetadataSymbolizer().functionNames(in: machO)
            metadataNames = metadata.unique
            Self.mergeMetadataFolds(metadata.folded, into: &foldedByAddress, labels: labelByAddress)
        }
        let helpers = recognizedHelpers(in: machO, boundaries: boundaries, labels: labelByAddress)
        metadataNames.merge(helpers.names) { a, _ in a }
        let foldSuspects = self.foldSuspects(in: machO, labels: labelByAddress, metadataNames: metadataNames,
                                             folded: foldedByAddress, objcIndex: objcIndex)
        let referenceFolds = foldedByAddress.merging(foldSuspects) { a, _ in a }

        func span(_ index: Int) -> (start: UInt64, stop: UInt64) {
            let end = CodeSection.containing(boundaries[index], in: sections)!.range.upperBound
            return (boundaries[index], min(index + 1 < boundaries.count ? boundaries[index + 1] : end, end))
        }

        // Cross-function name index. `referenceIndex` and `swiftTargets` read only
        // name-level fields, so name-only stubs (no instructions) suffice.
        // Scoped: a function record per boundary (312 bytes each, 20 MB on
        // GoodLinks) is not held through pass 1, where the footprint peaks;
        // `swiftTargets` needs only which of them are Swift.
        let (indexedNames, swiftStubStarts): ([UInt64: String], [UInt64]) = {
            let stubs = boundaries.map {
                makeFunction(start: $0, instructions: [], labelByAddress: labelByAddress,
                             foldedByAddress: foldedByAddress,
                             metadataNames: metadataNames, objcIndex: objcIndex, in: machO)
            }
            let names = referenceIndex(
                functions: stubs, labelByAddress: labelByAddress,
                metadataNames: metadataNames, objcIndex: objcIndex,
                foldedByAddress: foldedByAddress, foldSuspects: foldSuspects, in: machO
            )
            return (names, stubs.filter {
                $0.objcMethod == nil && (Self.isSwiftMangled($0.symbol) || $0.source == .metadata)
            }.map(\.startAddress))
        }()
        let cacheSymbols = CacheSymbolResolver(machO: machO)
        var names = indexedNames
        // Pass 1: gather cross-image call targets, one function's instructions at
        // a time, then resolve once — reproduces `crossImageNames` without holding
        // the whole image.
        var targets = Set<UInt64>()
        var indirectResultUses: [UInt64: IndirectResultUse] = [:]
        var registerSummaries: [UInt64: CalleeRegisterSummary] = [:]
        var outlinedFragments: [UInt64: OutlinedFragment] = [:]
        let isFunction = { (target: UInt64) in callableStarts.contains(target) }
        let arcReferences = arcFunctionReferences(in: machO)
        let namedABIReferences = nonThrowingABIFunctionReferences(in: machO)
        // Names and function membership are fixed for this summary pass.
        // Remember unknown arities too; sharing an address across images
        // must never share this image-local result.
        var summaryArities: [UInt64: Int?] = [:]
        let arity = { [names] target in
            if let cached = summaryArities[target] { return cached }
            let result = self.knownArity(ofCallTarget: target, names: names, cacheSymbols: cacheSymbols,
                                         arcFunctions: arcReferences, abiFunctions: namedABIReferences, isFunction: isFunction)
            summaryArities[target] = .some(result)
            return result
        }
        let fileRanges = FileBackedRanges(standalone: machO)
        let importStubs = CodeSection.importStubRanges(of: machO)
        let isImportStub = { (target: UInt64) in importStubs.contains { $0.contains(target) } }
        let isStackProbe = stackProbeRecognizer(in: machO, importStubs: importStubs)
        var swiftTargets = Set(labelByAddress.compactMap { address, symbol in
            Self.isSwiftMangled(symbol) ? address : nil
        })
        swiftTargets.formUnion(metadataNames.keys)
        // A recognised IRGen helper is a C function: its x20 is no `self`.
        swiftTargets.subtract(metadataNames.filter { Self.helperShapeNames.contains($0.value) }.keys)
        swiftTargets.formUnion(swiftStubStarts)
        swiftTargets.formUnion(swiftStubAddresses(in: machO))
        swiftTargets.subtract(objcIndex.addresses)
        swiftTargets.subtract(goData.keys)
        var hasEntryRoleConsumer = Self.needsEntryRegisterProofs(
            in: machO, names: names, folded: foldedByAddress, swiftTargets: swiftTargets)
        let section = textSection(in: machO)
        func decode(_ span: (start: UInt64, stop: UInt64), using decoder: TextSection?) -> [Instruction] {
            // Keep the data entry as an empty named row. The next independently
            // recorded start still has its own span and normal decoder path.
            guard goData[span.start] == nil else { return [] }
            return decoder?.instructions(span: span) ?? capstoneInstructions(in: machO, span: span)
        }
        func decodeAt(_ address: UInt64) -> [Instruction] {
            guard goData[address] == nil else { return [] }
            return decodeFunction(at: address, boundaries: boundaries, in: machO, section: section)
        }
        for index in boundaries.indices {
            // Muted: pass 2 decodes the same span again and records its events.
            let instructions = Probe.muted { decode(span(index), using: section) }
            hasEntryRoleConsumer = hasEntryRoleConsumer || Self.hasRawSwiftCall(in: instructions)
            collectUnnamedCallTargets(in: instructions, names: names, into: &targets)
            // The callee-side x8 fact every caller's analysis consults (see
            // `PerFunctionContext.indirectResultUses`); decoded here so pass 2
            // need not look ahead.
            if !instructions.isEmpty {
                let function = makeFunction(
                    start: boundaries[index], instructions: instructions,
                    labelByAddress: labelByAddress, foldedByAddress: foldedByAddress,
                    metadataNames: metadataNames, objcIndex: objcIndex, in: machO
                )
                indirectResultUses[boundaries[index]] = Self.indirectResultUse(of: function)
                // Without a dyld cache no later pass renames anything, so a
                // fragment no call may inline is not held through pass 1,
                // where this run's footprint peaks; with one, the names it
                // adds decide (`inlinableFragments`, after the resolve).
                if let fragment = OutlinedFragment(start: boundaries[index], instructions: function.instructions),
                   cacheSymbols != nil || Self.mayInline(fragment, named: names[boundaries[index]]) {
                    outlinedFragments[boundaries[index]] = fragment
                }
                registerSummaries[boundaries[index]] = CalleeRegisterSummary.of(
                    Self.withJumpTables(function, machO: machO, ranges: fileRanges),
                    calleeArity: arity, isFunction: isFunction, isImportStub: isImportStub, isStackProbe: isStackProbe)
            }
        }
        // Reads first: whether a callee uses the caller's x29 is part of
        // the effect the clobber closure carries.
        let memorySpanIndex = Dictionary(boundaries.indices.map { (boundaries[$0], $0) }, uniquingKeysWith: { a, _ in a })
        CalleeRegisterSummary.refineMemory(&registerSummaries) { start, effects in
            guard let index = memorySpanIndex[start] else { return nil }
            return Probe.muted {
                let function = makeFunction(start: start, instructions: decode(span(index), using: section),
                    labelByAddress: labelByAddress, foldedByAddress: foldedByAddress,
                    metadataNames: metadataNames, objcIndex: objcIndex, in: machO)
                return CalleeRegisterSummary.of(Self.withJumpTables(function, machO: machO, ranges: fileRanges),
                    calleeEffects: effects, calleeArity: arity, isFunction: isFunction, isImportStub: isImportStub, isStackProbe: isStackProbe)
            }
        }
        CalleeRegisterSummary.closeOverReads(&registerSummaries, takesAsyncContext: { target in
            isImportStub(target) && CalleeRegisterSummary.isAsyncSignature(names[target])
        })
        // Keep the arity closure's original name snapshot. The complete name
        // index is needed here only to decide whether positive entry-role
        // proofs have any possible consumer in this image.
        names = resolveCrossImageNames(targets, into: names, resolver: cacheSymbols)
        let rebuildingEntryRoles = hasEntryRoleConsumer || Self.needsEntryRegisterProofs(
            in: machO, names: names, folded: foldedByAddress, swiftTargets: swiftTargets)
        // Clobbers and reloads carried through calls; the few functions
        // whose callees change anything are decoded again.
        let spanIndex = Dictionary(boundaries.indices.map { (boundaries[$0], $0) }, uniquingKeysWith: { a, _ in a })
        CalleeRegisterSummary.closeOverCalls(&registerSummaries, rebuildingEntryRoles: rebuildingEntryRoles) { start, effects, readFacts, reusePreservation in
            guard let index = spanIndex[start] else { return nil }
            let instructions = Probe.muted { decode(span(index), using: section) }
            guard !instructions.isEmpty else { return nil }
            let function = makeFunction(
                start: start, instructions: instructions,
                labelByAddress: labelByAddress, foldedByAddress: foldedByAddress,
                metadataNames: metadataNames, objcIndex: objcIndex, in: machO
            )
            return Probe.muted {
                CalleeRegisterSummary.recomputingPreservation(
                    Self.withJumpTables(function, machO: machO, ranges: fileRanges),
                    retainingReadsFrom: readFacts, reusingPreservation: reusePreservation,
                    rebuildingEntryRoles: rebuildingEntryRoles, calleeEffects: effects, calleeArity: arity,
                    isFunction: isFunction, isImportStub: isImportStub, isStackProbe: isStackProbe)
            }
        }
        names = resolveCrossImageNames(targets, into: names, resolver: cacheSymbols)
        outlinedFragments = Self.inlinableFragments(outlinedFragments, names: names)
        if rebuildingEntryRoles { CalleeRegisterSummary.closeOverProvenEntryReads(&registerSummaries) }
        let resolver = ReferenceResolver(
            names: names,
            stringRanges: stringSectionRanges(in: machO),
            machO: machO,
            demangleSymbol: { self.demangle($0) },
            selectors: ObjCSelectors.selectorTable(in: machO),
            cfStringRange: sectionRange(named: "__cfstring", in: machO),
            cacheSymbols: cacheSymbols,
            cacheReader: machO.fullCache.map { CacheReader(full: $0) },
            arcFunctions: arcFunctionReferences(in: machO),
            nonThrowingABIFunctions: namedABIReferences,
            boxedExistentialProjectionBodies: helpers.boxedExistentialProjections,
            fileRanges: fileRanges,
            foldedCandidates: referenceFolds,
            witnessTables: foldedByAddress.isEmpty ? [] : witnessTables(in: machO),
            protocolDescriptorSymbols: protocolDescriptorSymbols(in: machO),
            importedStubFunctions: importedStubFunctions(in: machO),
            specializationSymbols: ReferenceResolver.specializationSymbols(
                labels: labelByAddress, names: names, folded: referenceFolds),
            compilerHelperGPInputPrefixes: ReferenceResolver.compilerHelperGPInputPrefixes(
                labels: labelByAddress, names: names, folded: referenceFolds)
        )
        CalleeRegisterSummary.closeOverCallerFrameReach(&registerSummaries)
        CalleeRegisterSummary.closeOverFieldWrites(&registerSummaries, arcIdentityContract: { target, callee in
            resolver.arcIdentityContract(at: target, named: callee)
        }, namedABIContract: { target, callee in
            resolver.namedABIContract(at: target, named: callee)
        }) { names[$0] }

        // Async funclet chains, from the hint sections plus a decode of just the
        // funclets' own spans, so the grouping costs no whole-image residency.
        let asyncIndex = asyncFuncletIndex(
            in: machO, boundaries: Set(boundaries),
            instructions: { decodeAt($0) },
            nameOf: { names[$0] }
        )
        let enumCaseIndex = EnumCaseIndex.build(in: machO)
        let classTypeIndex = ClassTypeIndex.build(in: machO).adding(demangleCache.nominalTypes)
        // The chain pass decodes each chain's funclets once more, on demand, so
        // it still holds nothing beyond one chain at a time.
        let chainSlots = asyncChainSlots(
            index: asyncIndex,
            function: { address in
                let instructions = decodeAt(address)
                guard !instructions.isEmpty else { return nil }
                let function = makeFunction(
                    start: address, instructions: instructions,
                    labelByAddress: labelByAddress, foldedByAddress: foldedByAddress,
                    metadataNames: metadataNames, objcIndex: objcIndex, in: machO
                )
                return asyncIndex.info(for: address, parentName: { names[$0] })
                    .map(function.attachingAsyncFunclet) ?? function
            },
            enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex
        )
        let fieldMaps = (try? FieldMapBuilder.build(in: machO)) ?? [:]
        // Every closure is done: analysis reads only the facts.
        let finished = CalleeRegisterFacts.finish(&registerSummaries, externalPreservesSwiftError: { target in
                    guard let callee = resolver.callTargetName(at: target) else { return false }
                    return ValueTracer.hasNonThrowingLanguageContract(callee)
                        || resolver.nonThrowingABIContract(at: target, named: callee)
                }, body: { start in
                    let instructions = decodeAt(start)
                    guard instructions.first?.address == start else { return nil }
                    return Self.withJumpTables(DisassembledFunction(symbol: "sub_\(String(start, radix: 16))",
                        demangledName: nil, startAddress: start, instructions: instructions, source: .address),
                        machO: machO, ranges: fileRanges)
                }, calleeArity: arity)
        let context = PerFunctionContext(
            resolver: resolver.withSwiftErrorBodyProofs(finished.facts), swiftTargets: swiftTargets,
            goFunctions: goFunctions(in: machO), objcIndex: objcIndex,
            fieldMaps: fieldMaps,
            selfIndex: SelfTypeIndex.build(in: machO),
            vtableIndex: VTableIndex.build(in: machO),
            enumCaseIndex: enumCaseIndex,
            payloadEnumIndex: PayloadEnumCaseIndex.build(in: machO),
            classTypeIndex: classTypeIndex,
            classParameterFields: ClassParameterFieldIndex.build(
                in: machO, fieldMaps: fieldMaps, classTypeIndex: classTypeIndex, demangle: demangle),
            indirectResultUses: indirectResultUses,
            registerSummaries: finished.registerFacts,
            outlinedFragments: outlinedFragments,
            callerProvenResults: finished.callerProvenResults,
            asyncIndex: asyncIndex, asyncChainSlots: chainSlots
        )

        // Pass 2: decode each span, analyse, render, release. `segment` skips a
        // span that decodes to nothing, so this does too.
        var rendered: [T] = []
        rendered.reserveCapacity(boundaries.count)
        let total = boundaries.count
        if Self.analysesInParallel(machO: machO, resolver: context.resolver) {
            // Each function's analysis reads only the finished context, so
            // functions are analysed across the cores in bounded batches and
            // handed to `transform` in input order: the same results, in the
            // same order, as the loop below.
            _ = machO.cache // resolve MachOKit's lazy memo once, before any reader thread
            let frozenNames = names, frozenLabels = labelByAddress, frozenFolds = foldedByAddress
            let work = ParallelPassTwo(section: section) { index, decoder in
                let instructions = decode(span(index), using: decoder)
                let function = self.makeFunction(
                    start: boundaries[index], instructions: instructions,
                    labelByAddress: frozenLabels, foldedByAddress: frozenFolds,
                    metadataNames: metadataNames, objcIndex: objcIndex, in: machO
                )
                guard !instructions.isEmpty else { return function }
                let grouped = asyncIndex.info(for: function.startAddress, parentName: { frozenNames[$0] })
                    .map(function.attachingAsyncFunclet) ?? function
                return self.analyzeFunction(grouped, context: context)
            }
            var start = 0
            while start < total {
                let end = min(start + Self.parallelBatch, total)
                let functions = Parallel.mapChunks(start ..< end, chunk: Self.parallelChunk) { range in
                    work.analyze(range)
                }
                for function in functions { rendered.append(transform(function)) }
                if let progress { progress(end, total) }
                start = end
            }
            return rendered
        }
        for index in boundaries.indices {
            let instructions = decode(span(index), using: section)
            if instructions.isEmpty {
                // A marked start whose bytes are not code is shown as such,
                // not left out.
                rendered.append(transform(makeFunction(
                    start: boundaries[index], instructions: [],
                    labelByAddress: labelByAddress, foldedByAddress: foldedByAddress,
                    metadataNames: metadataNames, objcIndex: objcIndex, in: machO
                )))
            } else {
                let function = makeFunction(
                    start: boundaries[index], instructions: instructions,
                    labelByAddress: labelByAddress, foldedByAddress: foldedByAddress,
                    metadataNames: metadataNames, objcIndex: objcIndex, in: machO
                )
                let grouped = asyncIndex.info(for: function.startAddress, parentName: { names[$0] })
                    .map(function.attachingAsyncFunclet) ?? function
                rendered.append(transform(analyzeFunction(grouped, context: context)))
            }
            // Throttled so the callback overhead is negligible on a 100k-function
            // image; always report the final position so the display completes.
            if let progress, index % 256 == 0 || index == total - 1 {
                progress(index + 1, total)
            }
        }
        return rendered
    }

    /// Whether an address a call reaches is `___chkstk_darwin`: a GOT slot
    /// the loader binds to it, or an import stub whose `adrp; ldr; br`
    /// loads such a slot. For the preservation summary, which runs before
    /// any name is resolved. Results are cached; lookups only.
    func stackProbeRecognizer(in machO: MachOFile, importStubs: [Range<UInt64>]) -> (UInt64) -> Bool {
        let resolver = ReferenceResolver(names: [:], stringRanges: [], machO: machO, demangleSymbol: { _ in nil })
        let cache = Mutex<[UInt64: Bool]>([:])
        return { address in
            if let known = cache.withLock({ $0[address] }) { return known }
            var result = resolver.loadedName(at: address) == "__chkstk_darwin"
            // An import stub lies outside the code sections the decoder
            // reads (`decodeText`), so its three instructions are decoded
            // from its own bytes: through the code sections a stub decoded
            // to nothing, and a probe called through one went unrecognised.
            if !result, importStubs.contains(where: { $0.contains(address) }),
               let bytes = self.sectionBytes(address: address, size: 12, in: machO), let engine = CapstoneEngine() {
                let stub = engine.disassemble(bytes, address: address).map(Self.instruction(decoded:))
                if stub.count == 3, let slot = CalleeRegisterSummary.stackProbeAddress(
                    of: Instruction(address: stub[2].address, text: stub[2].text, controlFlow: .call,
                                    branchTarget: nil, detail: stub[2].detail),
                    in: stub, index: [stub[2].address: 2]) {
                    result = resolver.loadedName(at: slot) == "__chkstk_darwin"
                }
            }
            cache.withLock { $0[address] = result }
            return result
        }
    }

    /// Functions per batch of pass 2: what is analysed and held at once
    /// before `transform` releases it.
    static let parallelBatch = 256
    /// Consecutive functions one thread analyses, with one decoder.
    static let parallelChunk = 8

    /// Whether pass 2 may analyse functions concurrently. Not while a probe
    /// records (its events must keep their order), not for a dyld-cache
    /// image (its resolver's cache reader keeps unlocked memo state), and
    /// not when `SWIFTDC_SERIAL` is set, which is the A/B switch and the
    /// determinism oracle for this path.
    static func analysesInParallel(machO: MachOFile, resolver: ReferenceResolver) -> Bool {
        !Probe.isActive && !machO.isLoadedFromDyldCache
            && resolver.cacheSymbols == nil && resolver.cacheReader == nil
            && ProcessInfo.processInfo.environment["SWIFTDC_SERIAL"] == nil
            && ProcessInfo.processInfo.activeProcessorCount > 1
    }

    /// Pass 2's per-function work handed to the worker threads. Unchecked
    /// because it captures the image and the context, which are only read
    /// once pass 1 ends: their caches are lock-guarded (`SelfMemberCache`,
    /// `CallResultBankCache`, `ChainedFixupTable`, `DemangleCache`), the one
    /// unguarded memo (`MachOFile.cache`) is resolved before the threads
    /// start, and each chunk decodes with an engine of its own.
    struct ParallelPassTwo: @unchecked Sendable {
        let section: TextSection?
        let body: (Int, TextSection?) -> DisassembledFunction

        init(section: TextSection?, body: @escaping (Int, TextSection?) -> DisassembledFunction) {
            self.section = section
            self.body = body
        }

        func analyze(_ range: Range<Int>) -> [DisassembledFunction] {
            let decoder = section?.withOwnEngine()
            return range.map { body($0, decoder) }
        }
    }

    /// Disassemble only the functions beginning at `addresses`, each decoded up
    /// to the next function boundary. Lets a caller classify a handful of
    /// Objective-C accessor IMPs without decoding the whole binary.
    ///
    /// `groupsAsyncFunclets: false` skips the async funclet grouping, which
    /// in an image without Swift's async hint sections decodes every function
    /// start; a caller that only reads these bodies (accessor classification)
    /// has no async function to group.
    ///
    /// `prefixBytes` decodes at most that much of each extent: in an image
    /// with no LC_FUNCTION_STARTS (Electron Framework, 140 MB of `__text`)
    /// the next boundary can be megabytes away, and `objc` decoding every
    /// accessor that far passed 6 GB.
    public func disassembleFunctions(
        at addresses: Set<UInt64>,
        in machO: MachOFile,
        prefixBytes: UInt64? = nil,
        groupsAsyncFunclets: Bool = true
    ) async -> [DisassembledFunction] {
        guard !addresses.isEmpty else { return [] }
        let objcIndex = ObjCMetadataIndex.build(in: machO)
        let labels = symbolLabels(in: machO)
        var boundarySet = Set(functionStarts(of: machO))
        boundarySet.formUnion(objcIndex.addresses)
        boundarySet.formUnion(labels.keys)
        let boundaries = boundarySet.sorted()
        let sections = codeSections(in: machO)

        let instructions = addresses.sorted().flatMap { start -> [Instruction] in
            guard let end = CodeSection.containing(start, in: sections)?.range.upperBound else { return [] }
            var low = 0, high = boundaries.count
            while low < high {
                let mid = (low + high) / 2
                if boundaries[mid] <= start { low = mid + 1 } else { high = mid }
            }
            var stop = min(low < boundaries.count ? boundaries[low] : end, end)
            if let prefixBytes, stop - start > prefixBytes { stop = start + prefixBytes }
            guard stop > start else { return [] }
            return capstoneInstructions(in: machO, span: (start, stop))
        }
        guard !instructions.isEmpty else { return [] }
        return await assemble(
            instructions: instructions,
            labelByAddress: labels,
            in: machO,
            functionFilter: nil,
            objcIndex: objcIndex,
            groupsAsyncFunclets: groupsAsyncFunclets
        )
    }

    /// What `disassembleFunctions(at:in:prefixBytes:groupsAsyncFunclets: false)`
    /// returns, one function at a time: each analysed function is handed to
    /// `transform` and released before the next is decoded, and only what
    /// `transform` returns stays resident, keyed by the function's start.
    ///
    /// The array call decoded every span into one instruction list and held
    /// it, the segmented functions, a copy of each with its jump tables for
    /// the register summaries, and every analysed function at once: `objc`
    /// on a large app passed 4.5 GB classifying accessors. This keeps the
    /// same cross-function state (names, cross-image names, register
    /// summaries, indirect-result uses), built the same way, but decodes a
    /// span again for each pass instead of holding it: one for the names
    /// and call targets, one for the summaries (which read the resolved
    /// names), one to analyse.
    ///
    /// No async grouping: a caller that only reads these bodies (accessor
    /// classification) has no async function to group.
    func analyzeEachFunction<T>(
        at addresses: Set<UInt64>,
        in machO: MachOFile,
        prefixBytes: UInt64? = nil,
        transform: (DisassembledFunction) -> T?
    ) async -> [UInt64: T] {
        guard !addresses.isEmpty else { return [:] }
        let objcIndex = ObjCMetadataIndex.build(in: machO)
        let labels = symbolLabels(in: machO)
        var spanBoundarySet = Set(functionStarts(of: machO))
        spanBoundarySet.formUnion(objcIndex.addresses)
        spanBoundarySet.formUnion(labels.keys)
        let spanBoundaries = spanBoundarySet.sorted()
        let sections = codeSections(in: machO)

        // Each requested address's decode span, as `disassembleFunctions`
        // cuts it. An empty span decodes nothing there either.
        let spans: [(start: UInt64, stop: UInt64)] = addresses.sorted().compactMap { start in
            guard let end = CodeSection.containing(start, in: sections)?.range.upperBound else { return nil }
            var low = 0, high = spanBoundaries.count
            while low < high {
                let mid = (low + high) / 2
                if spanBoundaries[mid] <= start { low = mid + 1 } else { high = mid }
            }
            var stop = min(low < spanBoundaries.count ? spanBoundaries[low] : end, end)
            if let prefixBytes, stop - start > prefixBytes { stop = start + prefixBytes }
            guard stop > start else { return nil }
            return (start, stop)
        }
        guard !spans.isEmpty else { return [:] }

        // From here on, what `assemble` builds, in its order.
        Probe.image(machO)
        var labelByAddress = labels
        goLabels(in: machO, adding: &labelByAddress)
        var boundaries = Set(functionStarts(of: machO))
        boundaries.formUnion(labelByAddress.keys)
        boundaries.formUnion(objcIndex.addresses)
        let unlabeled = boundaries.subtracting(labelByAddress.keys)
        var metadataNames: [UInt64: String] = [:]
        var metadataFolds: [UInt64: [String]] = [:]
        if Double(unlabeled.count) > Double(max(boundaries.count, 1)) * 0.25 {
            let metadata = MetadataSymbolizer().functionNames(in: machO)
            metadataNames = metadata.unique
            metadataFolds = metadata.folded
        }
        let sortedBoundaries = boundaries.sorted()
        let helpers = recognizedHelpers(in: machO, boundaries: sortedBoundaries, labels: labelByAddress)
        metadataNames.merge(helpers.names) { a, _ in a }
        var foldedByAddress = foldedSymbolAddresses(in: machO)
        Self.mergeMetadataFolds(metadataFolds, into: &foldedByAddress, labels: labelByAddress)
        let foldSuspects = self.foldSuspects(in: machO, labels: labelByAddress, metadataNames: metadataNames,
                                             folded: foldedByAddress, objcIndex: objcIndex)
        let referenceFolds = foldedByAddress.merging(foldSuspects) { a, _ in a }

        // One Capstone engine for every span; each span's bytes are read on
        // their own, so no section is held.
        let engine = CapstoneEngine()
        func decode(_ span: (start: UInt64, stop: UInt64)) -> [Instruction] {
            guard let engine else { return [] }
            var decoded: [Instruction] = []
            for section in sections {
                let lo = max(span.start, section.range.lowerBound)
                let hi = min(span.stop, section.range.upperBound)
                guard hi > lo, let bytes = sectionBytes(address: lo, size: Int(hi - lo), in: machO) else { continue }
                decoded += engine.disassemble(bytes, address: lo).map(Self.instruction(decoded:))
            }
            return decoded
        }
        // The functions of one span, as `segment` cuts the whole list: a
        // span ends at the next span boundary, so no function crosses two.
        let goData = goFunctions(in: machO)?.dataSpans ?? [:]
        func functions(of span: (start: UInt64, stop: UInt64)) -> [DisassembledFunction] {
            segment(
                decode(span), boundaries: boundaries, labelByAddress: labelByAddress,
                foldedByAddress: foldedByAddress, metadataNames: metadataNames, objcIndex: objcIndex,
                in: machO,
                sortedBoundaries: sortedBoundaries,
                dataSpans: goData.filter { $0.key >= span.start && $0.key < span.stop })
        }

        // Pass 1: name-level stubs for the name index, and every call
        // target; the ones the index leaves unnamed are the cross-image
        // targets `crossImageNames` resolves.
        var stubs: [DisassembledFunction] = []
        var spanOfStart: [UInt64: Int] = [:]
        var callTargets = Set<UInt64>()
        let cacheSymbols = CacheSymbolResolver(machO: machO)
        Probe.muted {
            for (index, span) in spans.enumerated() {
                for function in functions(of: span) {
                    collectUnnamedCallTargets(in: function.instructions, names: [:], into: &callTargets)
                    stubs.append(function.replacingInstructions([]))
                    if spanOfStart[function.startAddress] == nil { spanOfStart[function.startAddress] = index }
                }
            }
        }
        let names = referenceIndex(
            functions: stubs, labelByAddress: labelByAddress,
            metadataNames: metadataNames, objcIndex: objcIndex,
            foldedByAddress: foldedByAddress, foldSuspects: foldSuspects, in: machO
        )
        let targets = callTargets.filter { names[$0] == nil }
        let resolvedNames = cacheSymbols != nil
            ? resolveCrossImageNames(targets, into: names, resolver: cacheSymbols)
            : names
        let resolver = ReferenceResolver(
            names: resolvedNames,
            stringRanges: stringSectionRanges(in: machO),
            machO: machO,
            demangleSymbol: { self.demangle($0) },
            selectors: ObjCSelectors.selectorTable(in: machO),
            cfStringRange: sectionRange(named: "__cfstring", in: machO),
            cacheSymbols: cacheSymbols,
            cacheReader: machO.fullCache.map { CacheReader(full: $0) },
            arcFunctions: arcFunctionReferences(in: machO),
            nonThrowingABIFunctions: nonThrowingABIFunctionReferences(in: machO),
            boxedExistentialProjectionBodies: helpers.boxedExistentialProjections,
            fileRanges: FileBackedRanges(standalone: machO),
            foldedCandidates: referenceFolds,
            witnessTables: foldedByAddress.isEmpty ? [] : witnessTables(in: machO),
            protocolDescriptorSymbols: protocolDescriptorSymbols(in: machO),
            importedStubFunctions: importedStubFunctions(in: machO),
            specializationSymbols: ReferenceResolver.specializationSymbols(
                labels: labelByAddress, names: resolvedNames, folded: referenceFolds),
            compilerHelperGPInputPrefixes: ReferenceResolver.compilerHelperGPInputPrefixes(
                labels: labelByAddress, names: resolvedNames, folded: referenceFolds)
        )
        var swiftTargets = Set(labelByAddress.compactMap { address, symbol in
            Self.isSwiftMangled(symbol) ? address : nil
        })
        swiftTargets.formUnion(metadataNames.keys)
        swiftTargets.subtract(metadataNames.filter { Self.helperShapeNames.contains($0.value) }.keys)
        swiftTargets.formUnion(stubs.filter {
            $0.objcMethod == nil && (Self.isSwiftMangled($0.symbol) || $0.source == .metadata)
        }.map(\.startAddress))
        swiftTargets.formUnion(swiftStubAddresses(in: machO))
        swiftTargets.subtract(objcIndex.addresses)
        stubs = []

        // Keep declared entry/resume ABI roles even though this API recovers
        // no suspension edges or owned await results. An unnamed async entry
        // must not fall back to a C body's register count (hidden words
        // included), and a resume must not inherit its parent's parameters.
        let asyncHints = AsyncFuncletIndex.hintSections(in: machO) { address, size in
            self.sectionBytes(address: address, size: size, in: machO)
        }
        let asyncIndex = asyncHints.map {
            AsyncFuncletIndex.build(hints: $0, functionStarts: boundaries,
                instructions: { _ in [] }, nameOf: { _ in nil })
        } ?? .empty
        let fieldMaps = (try? FieldMapBuilder.build(in: machO)) ?? [:]
        let selfIndex = SelfTypeIndex.build(in: machO)
        let vtableIndex = VTableIndex.build(in: machO)
        let enumCaseIndex = EnumCaseIndex.build(in: machO)
        let payloadEnumIndex = PayloadEnumCaseIndex.build(in: machO)
        let classTypeIndex = ClassTypeIndex.build(in: machO).adding(demangleCache.nominalTypes)
        let chainSlots = asyncChainSlots(
            index: asyncIndex, function: { _ in nil },
            enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex
        )

        // Pass 2: the indirect-result uses and register summaries, as
        // `assemble` builds them, each body decoded again when it is read.
        let isFunction = { (target: UInt64) in boundaries.contains(target) }
        let importStubs = CodeSection.importStubRanges(of: machO)
        let isImportStub = { (target: UInt64) in importStubs.contains { $0.contains(target) } }
        let isStackProbe = stackProbeRecognizer(in: machO, importStubs: importStubs)
        var summaryArities: [UInt64: Int?] = [:]
        let arity = { target in
            if let cached = summaryArities[target] { return cached }
            let result = self.knownArity(
                ofCallTarget: target, names: resolver.names, cacheSymbols: cacheSymbols,
                arcFunctions: resolver.arcFunctions, abiFunctions: resolver.nonThrowingABIFunctions, isFunction: isFunction)
            summaryArities[target] = .some(result)
            return result
        }
        var indirectResultUses: [UInt64: IndirectResultUse] = [:]
        var summaries: [UInt64: CalleeRegisterSummary] = [:]
        var hasEntryRoleConsumer = Self.needsEntryRegisterProofs(
            in: machO, names: resolvedNames, folded: foldedByAddress, swiftTargets: swiftTargets)
        // The callees decoded below the requested functions, rebuilt from
        // their address when a closure reads them again.
        var calleeBodies = Set<UInt64>()
        // A callee decoded there replaces a requested function's body at the
        // same start, as it does in `assemble`'s `bodies`.
        func body(at start: UInt64) -> DisassembledFunction? {
            if !calleeBodies.contains(start), let index = spanOfStart[start] {
                return functions(of: spans[index]).first { $0.startAddress == start }
                    .map { Self.withJumpTables($0, machO: machO, ranges: resolver.fileRanges) }
            }
            guard calleeBodies.contains(start) else { return nil }
            return calleeBody(at: start, instructions: decodeFunction(at: start, boundaries: sortedBoundaries, in: machO))
        }
        func calleeBody(at start: UInt64, instructions: [Instruction]) -> DisassembledFunction? {
            guard !instructions.isEmpty else { return nil }
            return Self.withJumpTables(
                DisassembledFunction(
                    symbol: "sub_\(String(start, radix: 16))", demangledName: nil,
                    startAddress: start, instructions: instructions, source: .address),
                machO: machO, ranges: resolver.fileRanges)
        }
        // `assemble` keys both by function start, the first function at a
        // start winning.
        var firstAtStart: Set<UInt64> = []
        for span in spans {
            for function in Probe.muted({ functions(of: span) }) where firstAtStart.insert(function.startAddress).inserted {
                hasEntryRoleConsumer = hasEntryRoleConsumer || Self.hasRawSwiftCall(in: function.instructions)
                indirectResultUses[function.startAddress] = Self.indirectResultUse(of: function)
                if let summary = CalleeRegisterSummary.of(
                    Self.withJumpTables(function, machO: machO, ranges: resolver.fileRanges),
                    calleeArity: arity, isFunction: isFunction, isImportStub: isImportStub, isStackProbe: isStackProbe) {
                    summaries[function.startAddress] = summary
                }
            }
        }
        let ordinarySummaryRoots = Set(summaries.keys)
        var dependencies = Set(summaries.values.flatMap(\.callees))
        for span in spans {
            for function in Probe.muted({ functions(of: span) }) {
                dependencies.formUnion(swiftErrorIndirectBodyDependencies(in: function, resolver: resolver))
            }
        }
        var level = dependencies.filter {
            summaries[$0] == nil && boundaries.contains($0)
        }.sorted()
        var decodedCallees = 0
        while !level.isEmpty, decodedCallees < 512 {
            var next = Set<UInt64>()
            for target in level where decodedCallees < 512 && summaries[target] == nil {
                let instructions = Probe.muted {
                    self.decodeFunction(at: target, boundaries: sortedBoundaries, in: machO)
                }
                guard !instructions.isEmpty else { continue }
                hasEntryRoleConsumer = hasEntryRoleConsumer || Self.hasRawSwiftCall(in: instructions)
                decodedCallees += 1
                calleeBodies.insert(target)
                guard let callee = calleeBody(at: target, instructions: instructions), let summary = Probe.muted({
                    CalleeRegisterSummary.of(callee, calleeArity: arity, isFunction: isFunction, isImportStub: isImportStub, isStackProbe: isStackProbe)
                }) else { continue }
                summaries[target] = summary
                next.formUnion(summary.callees.filter { summaries[$0] == nil && boundaries.contains($0) })
            }
            level = next.sorted()
        }
        let registerSummaryStarts = Self.registerSummaryDependencies(ordinarySummaryRoots, in: summaries)
        CalleeRegisterSummary.refineMemory(&summaries) { start, effects in
            body(at: start).flatMap { function in
                Probe.muted {
                    CalleeRegisterSummary.of(function, calleeEffects: effects, calleeArity: arity,
                        isFunction: isFunction, isImportStub: isImportStub, isStackProbe: isStackProbe)
                }
            }
        }
        CalleeRegisterSummary.closeOverReads(&summaries, takesAsyncContext: { target in
            isImportStub(target) && CalleeRegisterSummary.isAsyncSignature(resolver.names[target])
        })
        let rebuildingEntryRoles = hasEntryRoleConsumer || Self.needsEntryRegisterProofs(
            in: machO, names: resolvedNames, folded: foldedByAddress, swiftTargets: swiftTargets)
        CalleeRegisterSummary.closeOverCalls(&summaries, rebuildingEntryRoles: rebuildingEntryRoles) { start, effects, readFacts, reusePreservation in
            body(at: start).flatMap { function in
                Probe.muted {
                    CalleeRegisterSummary.recomputingPreservation(
                        function, retainingReadsFrom: readFacts, reusingPreservation: reusePreservation,
                        rebuildingEntryRoles: rebuildingEntryRoles, calleeEffects: effects, calleeArity: arity, isFunction: isFunction,
                        isImportStub: isImportStub, isStackProbe: isStackProbe)
                }
            }
        }
        if rebuildingEntryRoles { CalleeRegisterSummary.closeOverProvenEntryReads(&summaries) }
        CalleeRegisterSummary.closeOverCallerFrameReach(&summaries)
        CalleeRegisterSummary.closeOverFieldWrites(&summaries, arcIdentityContract: { target, callee in
            resolver.arcIdentityContract(at: target, named: callee)
        }, namedABIContract: { target, callee in
            resolver.namedABIContract(at: target, named: callee)
        }) { resolvedNames[$0] }

        // Every closure is done: analysis reads only the facts.
        let finished = CalleeRegisterFacts.finish(&summaries, externalPreservesSwiftError: { target in
                    guard let callee = resolver.callTargetName(at: target) else { return false }
                    return ValueTracer.hasNonThrowingLanguageContract(callee)
                        || resolver.nonThrowingABIContract(at: target, named: callee)
                }, body: body, calleeArity: arity, projecting: registerSummaryStarts)
        let context = PerFunctionContext(
            resolver: resolver.withSwiftErrorBodyProofs(finished.facts), swiftTargets: swiftTargets,
            goFunctions: goFunctions(in: machO), objcIndex: objcIndex,
            fieldMaps: fieldMaps, selfIndex: selfIndex, vtableIndex: vtableIndex,
            enumCaseIndex: enumCaseIndex, payloadEnumIndex: payloadEnumIndex,
            classTypeIndex: classTypeIndex,
            classParameterFields: ClassParameterFieldIndex.build(
                in: machO, fieldMaps: fieldMaps, classTypeIndex: classTypeIndex, demangle: demangle),
            indirectResultUses: indirectResultUses,
            registerSummaries: finished.registerFacts,
            callerProvenResults: finished.callerProvenResults,
            asyncIndex: asyncIndex, asyncChainSlots: chainSlots
        )

        // Pass 3: analyse each function, keep what `transform` returns.
        var result: [UInt64: T] = [:]
        var seen: Set<UInt64> = []
        for span in spans {
            for function in functions(of: span) where seen.insert(function.startAddress).inserted {
                if let value = transform(analyzeFunction(function, context: context)) {
                    result[function.startAddress] = value
                }
            }
        }
        return result
    }

    // MARK: - Shared pipeline

    /// Segment the flat instruction stream into functions, name them, resolve
    /// operand references, and recover call arguments. Both front-ends — objdump
    /// (files) and Capstone (in-process/cache) — feed into this.
    private func assemble(
        instructions: [Instruction],
        labelByAddress objdumpLabels: [UInt64: String],
        in machO: MachOFile,
        functionFilter: String?,
        objcIndex providedObjCIndex: ObjCMetadataIndex? = nil,
        groupsAsyncFunclets: Bool = true,
        decodedWholeImage: Bool = false
    ) async -> [DisassembledFunction] {
        Probe.image(machO)
        warnOfUnreliableBoundaries(in: machO)
        var labelByAddress = objdumpLabels
        goLabels(in: machO, adding: &labelByAddress)
        // Function boundaries: LC_FUNCTION_STARTS ∪ label addresses. Function-
        // starts survive stripping, so this re-creates boundaries a label set
        // (objdump's, or a stripped cache image's exports) couldn't cover.
        let objcIndex = providedObjCIndex ?? ObjCMetadataIndex.build(in: machO)
        var boundaries = Set(functionStarts(of: machO))
        boundaries.formUnion(labelByAddress.keys)
        // An Objective-C IMP is itself a function start. This also recovers
        // methods omitted from LC_FUNCTION_STARTS, and provides names when the
        // nlist symbol was stripped.
        boundaries.formUnion(objcIndex.addresses)

        // Names from Swift metadata (class vtables + protocol witnesses) — worth
        // computing when many boundaries lack a symbol label (stripped binaries,
        // or an in-process decode with few/no symbols).
        let unlabeled = boundaries.subtracting(labelByAddress.keys)
        var metadataNames: [UInt64: String] = [:]
        var metadataFolds: [UInt64: [String]] = [:]
        if Double(unlabeled.count) > Double(max(boundaries.count, 1)) * 0.25 {
            let metadata = MetadataSymbolizer().functionNames(in: machO)
            metadataNames = metadata.unique
            metadataFolds = metadata.folded
        }
        let helpers = recognizedHelpers(in: machO, boundaries: boundaries.sorted(), labels: labelByAddress)
        metadataNames.merge(helpers.names) { a, _ in a }

        // Addresses the linker folded multiple distinct symbols onto (see
        // `foldedSymbolAddresses`): computed from the symbol table, so it is the
        // same on both front-ends regardless of what labels either produced.
        var foldedByAddress = foldedSymbolAddresses(in: machO)
        Self.mergeMetadataFolds(metadataFolds, into: &foldedByAddress, labels: labelByAddress)
        let foldSuspects = self.foldSuspects(in: machO, labels: labelByAddress, metadataNames: metadataNames,
                                             folded: foldedByAddress, objcIndex: objcIndex)
        let referenceFolds = foldedByAddress.merging(foldSuspects) { a, _ in a }

        var functions = segment(
            instructions,
            boundaries: boundaries,
            labelByAddress: labelByAddress,
            foldedByAddress: foldedByAddress,
            metadataNames: metadataNames,
            objcIndex: objcIndex,
            in: machO,
            emitsUndecodedSpans: decodedWholeImage,
            dataSpans: goFunctions(in: machO)?.dataSpans ?? [:]
        )

        // Resolve adrp/add(+ldr) operand references to function, type-descriptor,
        // string, and Swift-symbol names, and name direct call/branch targets.
        let cacheSymbols = CacheSymbolResolver(machO: machO)
        let resolvedNames = crossImageNames(
            for: functions,
            names: referenceIndex(
                functions: functions, labelByAddress: labelByAddress,
                metadataNames: metadataNames, objcIndex: objcIndex,
                foldedByAddress: foldedByAddress, foldSuspects: foldSuspects, in: machO
            ),
            resolver: cacheSymbols
        )
        let resolver = ReferenceResolver(
            names: resolvedNames,
            stringRanges: stringSectionRanges(in: machO),
            machO: machO,
            demangleSymbol: { self.demangle($0) },
            selectors: ObjCSelectors.selectorTable(in: machO),
            cfStringRange: sectionRange(named: "__cfstring", in: machO),
            cacheSymbols: cacheSymbols,
            cacheReader: machO.fullCache.map { CacheReader(full: $0) },
            arcFunctions: arcFunctionReferences(in: machO),
            nonThrowingABIFunctions: nonThrowingABIFunctionReferences(in: machO),
            boxedExistentialProjectionBodies: helpers.boxedExistentialProjections,
            fileRanges: FileBackedRanges(standalone: machO),
            foldedCandidates: referenceFolds,
            witnessTables: foldedByAddress.isEmpty ? [] : witnessTables(in: machO),
            protocolDescriptorSymbols: protocolDescriptorSymbols(in: machO),
            importedStubFunctions: importedStubFunctions(in: machO),
            specializationSymbols: ReferenceResolver.specializationSymbols(
                labels: labelByAddress, names: resolvedNames, folded: referenceFolds),
            compilerHelperGPInputPrefixes: ReferenceResolver.compilerHelperGPInputPrefixes(
                labels: labelByAddress, names: resolvedNames, folded: referenceFolds)
        )
        // Addresses whose callee uses the Swift calling convention, so `self` in
        // x20 is meaningful there.
        var swiftTargets = Set(labelByAddress.compactMap { address, symbol in
            Self.isSwiftMangled(symbol) ? address : nil
        })
        swiftTargets.formUnion(metadataNames.keys)
        // A recognised IRGen helper is a C function: its x20 is no `self`.
        swiftTargets.subtract(metadataNames.filter { Self.helperShapeNames.contains($0.value) }.keys)
        swiftTargets.formUnion(functions.filter {
            $0.objcMethod == nil && (Self.isSwiftMangled($0.symbol) || $0.source == .metadata)
        }.map(\.startAddress))
        // A Swift-mangled Objective-C entry thunk still receives self in x0.
        swiftTargets.formUnion(swiftStubAddresses(in: machO))
        swiftTargets.subtract(objcIndex.addresses)
        // Async funclet chains: group each resume funclet under its entry and
        // title the nameless ones after it. A funclet outside this decode (a
        // filtered run) is decoded on demand, so the grouping is whole-image.
        let byStart = Dictionary(functions.map { ($0.startAddress, $0) }, uniquingKeysWith: { a, _ in a })
        let sortedBoundaries = boundaries.sorted()
        let asyncIndex = groupsAsyncFunclets
            ? asyncFuncletIndex(
                in: machO, boundaries: boundaries,
                instructions: { address in
                    byStart[address]?.instructions
                        ?? self.decodeFunction(at: address, boundaries: sortedBoundaries, in: machO)
                },
                nameOf: { resolver.callTargetName(at: $0) }
            )
            : AsyncFuncletIndex.build(hints: nil, functionStarts: [], instructions: { _ in [] }, nameOf: { _ in nil })
        functions = functions.map { function in
            asyncIndex.info(for: function.startAddress, parentName: {
                byStart[$0]?.displayName ?? resolver.callTargetName(at: $0)
            }).map(function.attachingAsyncFunclet) ?? function
        }
        // The differentiator's two halves: what lives at an offset (FieldMap),
        // and whether the pointer in x20 is that type (SelfTypeIndex). Both are
        // metadata-sourced, so both survive stripping.
        let fieldMaps = (try? FieldMapBuilder.build(in: machO)) ?? [:]
        let selfIndex = SelfTypeIndex.build(in: machO)
        let vtableIndex = VTableIndex.build(in: machO)
        // No-payload enum case names, so an immediate tag returned from an
        // enum-typed function renders as `.case` instead of a bare integer.
        let enumCaseIndex = EnumCaseIndex.build(in: machO)
        // Payload-enum empty-case names, resolved only where the encoding is
        // statically provable (see `PayloadEnumCaseIndex`).
        let payloadEnumIndex = PayloadEnumCaseIndex.build(in: machO)
        // Class (reference) type names, so a single-register `Optional<SomeClass>`
        // (nil == 0) seeds like a scalar and its `!= nil` reconstructs, while a
        // value-typed (tagged) optional still declines.
        let classTypeIndex = ClassTypeIndex.build(in: machO).adding(demangleCache.nominalTypes)
        let groupedByStart = Dictionary(functions.map { ($0.startAddress, $0) }, uniquingKeysWith: { a, _ in a })
        // A filtered run decoded only what its filter selected, and a chain
        // needs every one of its funclets: the entry's stores are what a
        // resume reads back. Filtered to a resume alone, `hopped()` read
        // `observe(?)` where the whole image reads `observe(7)`. The rest of
        // a selected funclet's own chain is decoded here, as the streaming
        // path decodes it; no other chain is, and none of it is emitted.
        let chainDependencies = Self.asyncChainDependencies(
            chains: asyncIndex.chains, selected: Set(groupedByStart.keys))
        var dependencyFunclets: [UInt64: DisassembledFunction] = [:]
        for address in chainDependencies.sorted() {
            let instructions = decodeFunction(at: address, boundaries: sortedBoundaries, in: machO)
            guard Self.isDecodedFunclet(instructions, at: address) else { continue }
            let function = makeFunction(
                start: address, instructions: instructions,
                labelByAddress: labelByAddress, foldedByAddress: foldedByAddress,
                metadataNames: metadataNames, objcIndex: objcIndex, in: machO
            )
            dependencyFunclets[address] = asyncIndex.info(for: address, parentName: {
                byStart[$0]?.displayName ?? resolver.callTargetName(at: $0)
            }).map(function.attachingAsyncFunclet) ?? function
        }
        let chainSlots = asyncChainSlots(
            index: asyncIndex,
            function: { groupedByStart[$0] ?? dependencyFunclets[$0] },
            enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex
        )
        // The bodies the summaries decode, the filtered run's callees
        // included, are where a call site finds its outlined fragment.
        var outlinedFragments: [UInt64: OutlinedFragment] = [:]
        let finished: (facts: [UInt64: CalleeRegisterFacts], registerFacts: [UInt64: CalleeRegisterFacts], callerProvenResults: [UInt64: SwiftReturnRegister]) = {
                let isFunction = { (target: UInt64) in boundaries.contains(target) }
                let importStubs = CodeSection.importStubRanges(of: machO)
                let isImportStub = { (target: UInt64) in importStubs.contains { $0.contains(target) } }
                let isStackProbe = stackProbeRecognizer(in: machO, importStubs: importStubs)
                var summaryArities: [UInt64: Int?] = [:]
                let arity = { target in
                    if let cached = summaryArities[target] { return cached }
                    let result = self.knownArity(
                        ofCallTarget: target, names: resolver.names, cacheSymbols: cacheSymbols,
                        arcFunctions: resolver.arcFunctions, abiFunctions: resolver.nonThrowingABIFunctions, isFunction: isFunction)
                    summaryArities[target] = .some(result)
                    return result
                }
                // A summary reads a switch's `br` as the jump inside the body
                // it is, not as a tail call out of it.
                var bodies = Dictionary(
                    functions.map { ($0.startAddress, Self.withJumpTables($0, machO: machO, ranges: resolver.fileRanges)) },
                    uniquingKeysWith: { a, _ in a }
                )
                var summaries = Dictionary(
                    bodies.keys.sorted().compactMap { start in
                        bodies[start].flatMap { CalleeRegisterSummary.of($0, calleeArity: arity, isFunction: isFunction, isImportStub: isImportStub, isStackProbe: isStackProbe) }
                            .map { (start, $0) }
                    },
                    uniquingKeysWith: { a, _ in a }
                )
                var hasEntryRoleConsumer = Self.needsEntryRegisterProofs(
                    in: machO, names: resolvedNames, folded: foldedByAddress, swiftTargets: swiftTargets)
                    || bodies.values.contains { Self.hasRawSwiftCall(in: $0.instructions) }
                // A filtered run decodes its matches and their direct callees;
                // a clobber further down (a callee's callee) is decoded here, a
                // level at a time in address order, so the summaries see what
                // a whole-image run sees. A whole-image run decodes nothing.
                let ordinarySummaryRoots = Set(summaries.keys)
                var dependencies = Set(summaries.values.flatMap(\.callees))
                if !decodedWholeImage {
                    for body in bodies.values {
                        dependencies.formUnion(swiftErrorIndirectBodyDependencies(in: body, resolver: resolver))
                    }
                }
                var level = dependencies.filter {
                    summaries[$0] == nil && boundaries.contains($0)
                }.sorted()
                var decoded = 0
                while !level.isEmpty, decoded < 512 {
                    var next = Set<UInt64>()
                    for target in level where decoded < 512 && summaries[target] == nil {
                        let instructions = Probe.muted {
                            self.decodeFunction(at: target, boundaries: sortedBoundaries, in: machO)
                        }
                        guard !instructions.isEmpty else { continue }
                        hasEntryRoleConsumer = hasEntryRoleConsumer || Self.hasRawSwiftCall(in: instructions)
                        decoded += 1
                        let body = Self.withJumpTables(
                            DisassembledFunction(
                                symbol: "sub_\(String(target, radix: 16))", demangledName: nil,
                                startAddress: target, instructions: instructions, source: .address),
                            machO: machO, ranges: resolver.fileRanges)
                        bodies[target] = body
                        guard let summary = Probe.muted({
                            CalleeRegisterSummary.of(body, calleeArity: arity, isFunction: isFunction, isImportStub: isImportStub, isStackProbe: isStackProbe)
                        }) else { continue }
                        summaries[target] = summary
                        next.formUnion(summary.callees.filter { summaries[$0] == nil && boundaries.contains($0) })
                    }
                    level = next.sorted()
                }
                let registerSummaryStarts = Self.registerSummaryDependencies(ordinarySummaryRoots, in: summaries)
                CalleeRegisterSummary.refineMemory(&summaries) { start, effects in
                    bodies[start].flatMap { function in
                        Probe.muted {
                            CalleeRegisterSummary.of(function, calleeEffects: effects, calleeArity: arity,
                                isFunction: isFunction, isImportStub: isImportStub, isStackProbe: isStackProbe)
                        }
                    }
                }
                CalleeRegisterSummary.closeOverReads(&summaries, takesAsyncContext: { target in
                    isImportStub(target) && CalleeRegisterSummary.isAsyncSignature(resolver.names[target])
                })
                let rebuildingEntryRoles = hasEntryRoleConsumer || Self.needsEntryRegisterProofs(
                    in: machO, names: resolvedNames, folded: foldedByAddress, swiftTargets: swiftTargets)
                CalleeRegisterSummary.closeOverCalls(&summaries, rebuildingEntryRoles: rebuildingEntryRoles) { start, effects, readFacts, reusePreservation in
                    bodies[start].flatMap { function in
                        Probe.muted {
                            CalleeRegisterSummary.recomputingPreservation(
                                function, retainingReadsFrom: readFacts, reusingPreservation: reusePreservation,
                                rebuildingEntryRoles: rebuildingEntryRoles, calleeEffects: effects, calleeArity: arity, isFunction: isFunction,
                                isImportStub: isImportStub, isStackProbe: isStackProbe)
                        }
                    }
                }
                if rebuildingEntryRoles { CalleeRegisterSummary.closeOverProvenEntryReads(&summaries) }
                CalleeRegisterSummary.closeOverCallerFrameReach(&summaries)
                CalleeRegisterSummary.closeOverFieldWrites(&summaries, arcIdentityContract: { target, callee in
                    resolver.arcIdentityContract(at: target, named: callee)
                }, namedABIContract: { target, callee in
                    resolver.namedABIContract(at: target, named: callee)
                }) { resolvedNames[$0] }
                for (start, body) in bodies where registerSummaryStarts.contains(start) {
                    outlinedFragments[start] = OutlinedFragment(start: start, instructions: body.instructions)
                }
                outlinedFragments = Self.inlinableFragments(outlinedFragments, names: resolvedNames)
                return CalleeRegisterFacts.finish(&summaries, externalPreservesSwiftError: { target in
                    guard let callee = resolver.callTargetName(at: target) else { return false }
                    return ValueTracer.hasNonThrowingLanguageContract(callee)
                        || resolver.nonThrowingABIContract(at: target, named: callee)
                }, body: { bodies[$0] }, calleeArity: arity, projecting: registerSummaryStarts)
            }()
        let context = PerFunctionContext(
            resolver: resolver.withSwiftErrorBodyProofs(finished.facts), swiftTargets: swiftTargets,
            goFunctions: goFunctions(in: machO), objcIndex: objcIndex,
            fieldMaps: fieldMaps, selfIndex: selfIndex, vtableIndex: vtableIndex,
            enumCaseIndex: enumCaseIndex, payloadEnumIndex: payloadEnumIndex,
            classTypeIndex: classTypeIndex,
            classParameterFields: ClassParameterFieldIndex.build(
                in: machO, fieldMaps: fieldMaps, classTypeIndex: classTypeIndex, demangle: demangle),
            indirectResultUses: Dictionary(
                functions.map { ($0.startAddress, Self.indirectResultUse(of: $0)) },
                uniquingKeysWith: { a, _ in a }
            ),
            registerSummaries: finished.registerFacts,
            outlinedFragments: outlinedFragments,
            callerProvenResults: finished.callerProvenResults,
            asyncIndex: asyncIndex, asyncChainSlots: chainSlots
        )
        functions = functions.map { analyzeFunction($0, context: context) }

        guard let needle = functionFilter?.lowercased(), !needle.isEmpty else {
            return functions
        }
        if let address = Self.filterAddress(needle) {
            // From its start, which an undecodable first word leaves before
            // its first instruction.
            return functions.filter { function in
                guard let last = function.instructions.last?.address else { return false }
                return function.startAddress <= address && address <= last
            }
        }
        return functions.filter {
            $0.symbol.lowercased().contains(needle)
                || ($0.demangledName?.lowercased().contains(needle) ?? false)
                || ($0.semanticName?.lowercased().contains(needle) ?? false)
                || foldedSymbolMatches($0, needle: needle)
        }
    }

    /// Whether `needle` (case-insensitive) is in one of the symbols folded
    /// onto `function`'s address, raw or demangled. A folded address
    /// declines to pick one of its symbols, so each of them selects it:
    /// `-f` on any folded symbol printed "No function matched" for a symbol
    /// the binary exports.
    public func foldedSymbolMatches(_ function: DisassembledFunction, needle: String) -> Bool {
        foldedSymbolMatches(candidates: function.foldedCandidates, needle: needle)
    }

    /// `foldedSymbolMatches(_:needle:)` over a function's folded symbols alone.
    public func foldedSymbolMatches(candidates: [String]?, needle: String) -> Bool {
        let needle = needle.lowercased()
        return (candidates ?? []).contains { candidate in
            candidate.lowercased().contains(needle)
                || (demangle(candidate).map { matchesName($0, needle: needle) } ?? false)
        }
    }

    /// Cross-function state, built once for a whole image, that the per-function
    /// analysis reads but never mutates. Bundled so the same `analyzeFunction`
    /// runs from both the array path (`assemble`) and the streaming path.
    struct PerFunctionContext {
        let resolver: ReferenceResolver
        let swiftTargets: Set<UInt64>
        /// The runtime's validated Go entries have their own register ABI.
        var goFunctions: GoFunctionTable? = nil
        let objcIndex: ObjCMetadataIndex
        let fieldMaps: [String: FieldMap]
        let selfIndex: SelfTypeIndex
        let vtableIndex: VTableIndex
        let enumCaseIndex: EnumCaseIndex
        let payloadEnumIndex: PayloadEnumCaseIndex
        let classTypeIndex: ClassTypeIndex
        /// The classes whose fields a free function names through a parameter.
        let classParameterFields: ClassParameterFieldIndex
        /// Function start → whether its body reads the incoming x8, so a call to
        /// it is known to write (or not write) through the caller's x8.
        var indirectResultUses: [UInt64: IndirectResultUse] = [:]
        /// Function start → what its body proves about the registers a call to
        /// it reads and clobbers, for callees no signature describes.
        var registerSummaries: [UInt64: CalleeRegisterFacts] = [:]
        /// Function start → its body, when it is short and straight-line
        /// enough to be an outlined fragment a call site can inline.
        var outlinedFragments: [UInt64: OutlinedFragment] = [:]
        /// Function start → the register its callers prove its result is in
        /// (`CalleeRegisterSummary.callerProvenResults`), for a function no
        /// signature describes.
        var callerProvenResults: [UInt64: SwiftReturnRegister] = [:]
        /// Async funclet chains and their suspension points.
        let asyncIndex: AsyncFuncletIndex
        /// Per resume funclet, the context-slot values definitely initialized
        /// before every entry suspension and stable throughout the chain.
        let asyncChainSlots: [UInt64: [Int: AbstractValue]]
        /// The members of `self`'s type each method's analysis looks up,
        /// computed once per type for the image.
        let selfMembers = SelfMemberCache()
        /// Where each callee's result is, computed once per callee name.
        let callResultBanks = CallResultBankCache()
    }

    /// Preserve the original direct-call summary boundary when additional
    /// fixed indirect targets are decoded solely for an error-register proof.
    private static func registerSummaryDependencies(
        _ roots: Set<UInt64>, in summaries: [UInt64: CalleeRegisterSummary]
    ) -> Set<UInt64> {
        var result = roots
        var pending = Array(roots)
        while let start = pending.popLast() {
            for target in summaries[start]?.callees ?? [] where summaries[target] != nil {
                if result.insert(target).inserted { pending.append(target) }
            }
        }
        return result
    }

    private func swiftErrorIndirectBodyDependencies(
        in function: DisassembledFunction, resolver: ReferenceResolver
    ) -> Set<UInt64> {
        guard function.instructions.contains(where: { $0.controlFlow == .call && $0.branchTarget == nil }) else { return [] }
        return Probe.muted {
            let analysis = ValueTracer().analyze(function)
            return Set(analysis.indirectControlFlowTargets.values.compactMap { resolver.fixedFunctionTarget(for: $0) })
        }
    }

    /// `name(at:ownedBy:)` per (address, type) and the accessor map of each
    /// type, for one image. Both are pure functions of the context's fixed
    /// resolver and vtable index, and every method of a type asked for the
    /// same ones: libSwiftSyntax's `SyntaxVisitor` has 880 methods whose
    /// default bodies fold up to 871 symbols onto one address, and rebuilding
    /// the map per method was 99% of a whole-image run. Lookups only, never
    /// iterated, so the cache cannot change an order.
    final class SelfMemberCache: Sendable {
        struct OwnedAddress: Hashable { let address: UInt64; let typeName: String }
        typealias Accessors = [String: (property: String, isGetter: Bool)]
        private let owned = Mutex<[OwnedAddress: String?]>([:])
        private let accessors = Mutex<[String: Accessors]>([:])

        func name(at address: UInt64, ownedBy typeName: String, resolver: ReferenceResolver) -> String? {
            let key = OwnedAddress(address: address, typeName: typeName)
            if let hit = owned.withLock({ $0[key] }) { return hit }
            let name = resolver.name(at: address, ownedBy: typeName)
            owned.withLock { $0[key] = name }
            return name
        }

        func accessors(of typeName: String, build: () -> Accessors) -> Accessors {
            if let hit = accessors.withLock({ $0[typeName] }) { return hit }
            let map = build()
            accessors.withLock { $0[typeName] = map }
            return map
        }
    }

    /// Build the async funclet index for an image. The hint sections are read
    /// through `sectionBytes`, so a dyld-cache image works too.
    func asyncFuncletIndex(
        in machO: MachOFile, boundaries: Set<UInt64>,
        instructions: (UInt64) -> [Instruction], nameOf: (UInt64) -> String?
    ) -> AsyncFuncletIndex {
        let hints = AsyncFuncletIndex.hintSections(in: machO) { address, size in
            self.sectionBytes(address: address, size: size, in: machO)
        }
        // The first consumer is the structured probe. Regular analysis has
        // no additional body decode or binding scan until it consumes this fact.
        // The concurrency runtime's entries by their binding, resolved at the
        // first transfer that claims one of its names.
        var runtimeStubs: [UInt64: RuntimeFunctionReference]?
        var cacheSymbols: CacheSymbolResolver??
        let isRuntimeEntry: (UInt64, String) -> Bool = { target, name in
            if machO.isLoadedFromDyldCache {
                if cacheSymbols == nil { cacheSymbols = .some(CacheSymbolResolver(machO: machO)) }
                return cacheSymbols??.concurrencyRuntimeContract(forCallTarget: target, named: name) == true
            }
            if runtimeStubs == nil {
                runtimeStubs = self.validatedFunctionReferences(in: machO) {
                    $0.permitsConcurrencyIdentity(named: $0.symbolName)
                }
            }
            return runtimeStubs?[target]?.permitsConcurrencyIdentity(named: name) == true
        }
        guard Probe.isActive else {
            return AsyncFuncletIndex.build(
                hints: hints, functionStarts: boundaries, instructions: instructions, nameOf: nameOf,
                isRuntimeEntry: isRuntimeEntry
            )
        }
        // Resolve the provider only for an otherwise eligible handoff. Names
        // used by the existing grouping pass remain presentation evidence.
        var allocatorReferences: [UInt64: RuntimeFunctionReference]?
        let evidence = AsyncDescriptorHandoff.Evidence(allocatorAt: { stub in
            if allocatorReferences == nil {
                allocatorReferences = self.validatedFunctionReferences(in: machO) {
                    $0.rawSymbol == "_swift_task_alloc"
                }
            }
            return allocatorReferences?[stub]
        }, descriptorAt: { address, entry in
            guard let ranges = FileBackedRanges(standalone: machO) else { return nil }
            return AsyncFunctionDescriptor.read(at: address, in: machO, ranges: ranges,
                codeSections: self.codeSections(in: machO),
                functionStarts: Set(Self.linkerFunctionStarts(of: machO)), expectedEntry: entry)
        })
        return AsyncFuncletIndex.build(
            hints: hints, functionStarts: boundaries, instructions: instructions, nameOf: nameOf,
            isRuntimeEntry: isRuntimeEntry, handoffEvidence: evidence
        )
    }

    /// `sectionBytes` for a file on disk, so a test can feed the hint-section
    /// reader without reaching the private reader.
    func sectionBytesForTesting(address: UInt64, size: Int, path: String) -> Data? {
        guard let machO = try? BinaryLoader.load(path: path) else { return nil }
        return sectionBytes(address: address, size: size, in: machO)
    }

    /// Decode one function on demand: from `address` to the next sorted boundary
    /// (or the end of `__text`).
    func decodeFunction(at address: UInt64, boundaries: [UInt64], in machO: MachOFile,
                        section: TextSection? = nil) -> [Instruction] {
        guard let end = CodeSection.containing(address, in: codeSections(in: machO))?.range.upperBound
        else { return [] }
        var low = 0, high = boundaries.count
        while low < high {
            let mid = (low + high) / 2
            if boundaries[mid] <= address { low = mid + 1 } else { high = mid }
        }
        let stop = min(low < boundaries.count ? boundaries[low] : end, end)
        return section?.instructions(span: (address, stop)) ?? capstoneInstructions(in: machO, span: (address, stop))
    }

    /// A function as the register summaries read it: with its jump tables, so
    /// a switch's `br` is control flow inside the body rather than a tail call
    /// that may read every argument register and skip the cases. The
    /// summaries are built before `analyzeFunction` recovers the same tables
    /// for the rest of the analysis.
    static func withJumpTables(
        _ function: DisassembledFunction, machO: MachOFile, ranges: FileBackedRanges?
    ) -> DisassembledFunction {
        let tables = JumpTables.recognize(in: function, machO: machO, ranges: ranges)
        return tables.isEmpty ? function : function.attachingSwitchTargets(tables)
    }

    /// Whether an instruction between a call and the use of its result would
    /// be reordered by printing the call at the use: another call or any
    /// control flow, an instruction without detail, or a write to memory
    /// other than the frame. Loads are not: the epilogue's `ldp x29, x30`
    /// between `bl _finalize` and `ret` turned `return _finalize()` into
    /// `let r0 = _finalize(); return r0` in 158 fixture lines.
    static func isOrderingEffect(_ insn: Instruction) -> Bool {
        guard insn.controlFlow == nil || insn.controlFlow == .sequential, let detail = insn.detail else { return true }
        let mnemonic = insn.text.prefix { !$0.isWhitespace }
        let writesMemory = mnemonic.hasPrefix("st") || mnemonic.hasPrefix("swp") || mnemonic.hasPrefix("cas")
            || ["ldadd", "ldclr", "ldeor", "ldset", "ldsmax", "ldsmin", "ldumax", "ldumin"].contains { mnemonic.hasPrefix($0) }
        guard writesMemory else { return false }
        for info in detail.operands {
            if case .memory(let base?, _, _) = info.operand, base.key == "sp" || base.key == "x29" {
                return false
            }
        }
        return true
    }

    /// Whether `value` depends on what memory holds. Everything but a
    /// constant, an address, an argument, self's pointer, a call's result and
    /// arithmetic on them does: a load's value is that of its moment, and
    /// `AbstractValue` does not say which moment.
    static func readsMemory(_ value: AbstractValue) -> Bool {
        switch value {
        case .immediate, .address, .argument, .selfPointer, .callResult: false
        case .binary(_, let lhs, let rhs): readsMemory(lhs) || readsMemory(rhs)
        case .unary(_, let operand): readsMemory(operand)
        case .select(let condition, let whenTrue, let whenFalse):
            readsMemory(condition) || readsMemory(whenTrue) || readsMemory(whenFalse)
        default: true
        }
    }

    /// The address a Swift String object word `(address − 32) | 1<<63`
    /// holds, for a literal's object (see `swiftLargeStringLiteral`).
    static func largeStringObjectAddress(_ value: AbstractValue) -> UInt64? {
        guard case .binary(.bitOr, let lhs, let rhs) = value else { return nil }
        for (word, flag) in [(lhs, rhs), (rhs, lhs)] {
            if case .immediate(0x8000_0000_0000_0000) = flag, case .address(let address) = word {
                return address
            }
        }
        return nil
    }

    static func fieldFailureLabel(_ failure: FieldLookupFailure) -> String {
        switch failure {
        case .pastInstanceSize: "past-instance-size"
        case .pastTrustedPrefix(_, let reason): "past-trusted-prefix: \(reason)"
        case .padding: "padding"
        case .noLayout(let reason): "no-layout: \(reason)"
        }
    }

    /// The complete per-function analysis: resolve references and call targets,
    /// recover the receiver convention and field maps, and enrich call arguments.
    /// Extracted verbatim from `assemble`'s map so both paths produce identical
    /// output by construction; the streaming path calls it one function at a time.
    func analyzeFunction(
        _ rawFunction: DisassembledFunction, context: PerFunctionContext
    ) -> DisassembledFunction {
        Probe.inFunction(rawFunction.startAddress, rawFunction.displayName) {
            Probe.timed(.analysisTime) { analyzeFunctionBody(rawFunction, context: context) }
        }
    }

    private func analyzeFunctionBody(
        _ rawFunction: DisassembledFunction, context: PerFunctionContext
    ) -> DisassembledFunction {
        var function = annotateReferences(in: rawFunction, resolver: context.resolver)
        function = annotateCallTargets(in: function, resolver: context.resolver)
        function = Self.droppingSelfBranchCallees(function)
        let inlined = inliningOutlinedFragments(in: function, context: context)
        function = inlined.function
        let tables = JumpTables.recognize(
            in: function, machO: context.resolver.machO, ranges: context.resolver.fileRanges)
        if !tables.isEmpty { function = function.attachingSwitchTargets(tables) }
        let cfg = FunctionCFG(function)

        let objcMethod = function.objcMethod
        // Runtime-added category IMPs (an accessibility bundle is almost all
        // of them) frequently have no ObjC metadata binding, yet their symbol
        // name carries the full method shape. Recover the receiver convention
        // from the symbol so `self` survives — without it x0 is never seeded
        // and every receiver renders `?`.
        var symbolEntry = objcMethod == nil ? Self.objcEntryFromSymbol(function.symbol) : nil
        // A direct method takes no `_cmd`: its arguments start at x1. Seeded
        // from x2, `-[DMBox mix:with:]` named its second argument `arg0`.
        // One no branch reaches is direct on its own entry's evidence.
        if case .objectiveC(let count, nil)? = symbolEntry,
           Self.isDirectObjCMethod(function.symbol, at: function.startAddress, in: context.objcIndex)
            || (Self.isUnlistedObjCMethod(function.symbol, at: function.startAddress, in: context.objcIndex)
                && ObjCDirectEntryProof.nilReceiverReturnsZero(function)) {
            symbolEntry = .objectiveC(argumentCount: count, scalarArguments: Dictionary(
                uniqueKeysWithValues: (0 ..< min(count, 7)).map { ("x\($0 + 1)", $0) }))
        }
        // A resume funclet is entered from the runtime, not called: its name
        // carries the parent's signature, but none of the parent's parameters
        // (nor `self`) is in a register here. Every live value was spilled to
        // the async context before the suspension, and the ABI preserves no
        // callee-saved register across it. Seeding `arg<n>` or x20 from the
        // signature would label the awaited result (x0) as the first parameter.
        let metadataFunclet = context.asyncIndex.funclets[function.startAddress]
        let isResumeFunclet = (function.asyncFunclet.map { !$0.isEntry } ?? false)
            || (metadataFunclet.map { $0.kind != nil || $0.ordinal != 0 } ?? false)
        let classSelfTypeName = objcMethod == nil && symbolEntry == nil && !isResumeFunclet
            ? Self.selfType(of: function, selfIndex: context.selfIndex, fieldMaps: context.fieldMaps,
                            classTypeIndex: context.classTypeIndex)
            : nil
        // A nonmutating HFA-struct instance method passes `self` decomposed in
        // SIMD registers rather than through x20, so it needs the value-self
        // path even when the name-based `selfType` already found the type (it
        // would otherwise seed x20, which this ABI leaves as garbage). The
        // HFA + no-`[x20]` guards inside confine it to exactly that shape.
        let valueSelf = objcMethod == nil && symbolEntry == nil && !isResumeFunclet
            ? Self.swiftValueTypeSelfFields(of: function, fieldMaps: context.fieldMaps,
                                            enumCaseIndex: context.enumCaseIndex, classTypeIndex: context.classTypeIndex)
            : nil
        let instanceSelfTypeName = classSelfTypeName ?? valueSelf?.typeName
        let resolver = context.resolver
        // A struct that the library defining it shows to be too large for
        // registers is one address register as well (`ProviderEvidence`).
        let importedByAddressTypes = ProviderEvidence.byAddressTypes(for: resolver.machO)
        let isOpaqueExistential: (String) -> Bool = {
            resolver.opaqueExistentialDescriptor(named: $0) != nil || importedByAddressTypes.contains($0)
        }
        let isClassBoundExistential: (String) -> Bool = { resolver.classBoundExistentialDescriptor(named: $0) != nil }
        let ordinaryEntry: MethodEntryConvention? = if isResumeFunclet {
            nil
        } else if let objcMethod {
            objcMethod.isInitializer
                ? .objectiveCInitializer(argumentCount: objcMethod.argumentCount,
                                         scalarArguments: Self.objcArgumentLocations(objcMethod))
                : .objectiveC(argumentCount: objcMethod.argumentCount,
                              scalarArguments: Self.objcArgumentLocations(objcMethod))
        } else if let symbolEntry {
            symbolEntry
        } else if let valueSelf {
            .swiftValueInstance(seededRegisters: valueSelf.seeded)
        } else if classSelfTypeName != nil || (!isResumeFunclet && symbolEntry == nil
                    && Self.swiftEnumSelfType(of: function, enumCaseIndex: context.enumCaseIndex) != nil) {
            {
                let arguments = Self.swiftArgumentRegisters(
                    of: function, enumCaseIndex: context.enumCaseIndex, classTypeIndex: context.classTypeIndex,
                    fieldMaps: context.fieldMaps, isOpaqueExistential: isOpaqueExistential,
                    isClassBoundExistential: isClassBoundExistential)
                return .swiftInstance(scalarArguments: arguments?.scalars ?? [:],
                                      existentialTables: arguments?.existentialTables ?? [:],
                                      genericMetadata: Self.selfMetadataRegister(
                                        of: function, selfType: classSelfTypeName, vtableIndex: context.vtableIndex,
                                        enumCaseIndex: context.enumCaseIndex, classTypeIndex: context.classTypeIndex,
                                        fieldMaps: context.fieldMaps))
            }()
        } else if let arguments = Self.swiftArgumentRegisters(of: function, enumCaseIndex: context.enumCaseIndex, classTypeIndex: context.classTypeIndex, fieldMaps: context.fieldMaps, isOpaqueExistential: isOpaqueExistential, isClassBoundExistential: isClassBoundExistential, keepingProvenPrefix: true) {
            {
                let metadata = Self.genericMetadataRegisters(
                    of: function, enumCaseIndex: context.enumCaseIndex,
                    classTypeIndex: context.classTypeIndex, fieldMaps: context.fieldMaps)
                return .swiftFunction(scalarArguments: arguments.scalars, genericMetadata: metadata,
                                      genericWitnessTables: Self.genericWitnessTableRegisters(of: function, metadata: metadata),
                                      existentialTables: arguments.existentialTables,
                                      argumentFields: arguments.fields.mapValues { [$0.argument, $0.offset] })
            }()
        } else if !DisassembledFunction.signatureKnown(displayName: function.analysisDisplayName, objcSignature: nil),
                  let summary = context.registerSummaries[function.startAddress], summary.provenArgumentCount > 0 {
            // No signature (a stripped `sub_…`, a C symbol): the body's own
            // reads prove its integer arguments, x0 through the highest
            // register it reads before writing, the gaps below filled as the
            // positional AAPCS64 assignment requires. Unseeded, every value
            // built from them was `?`, and `_cs_viaHelper` passed `(?, ?)`.
            .swiftFunction(scalarArguments: Dictionary(uniqueKeysWithValues:
                (0 ..< summary.provenArgumentCount).map { ("x\($0)", $0) }))
        } else {
            nil
        }
        // Isolation is absent from the mangled signature. Even without
        // grouping (analyzeEach), x0 may be a formal or the leading actor.
        let hasAsyncEntryABI = !isResumeFunclet && (function.asyncFunclet?.isEntry == true
            || (metadataFunclet.map { $0.parent == function.startAddress && $0.kind == nil && $0.ordinal == 0 } ?? false)
            || function.layoutName.flatMap { DisassembledFunction.splitSignature($0) }?.isAsync == true)
        // A partial-apply forwarder receives the closure's context in x20
        // (swiftself): the compiler emits it for exactly that. Its loads
        // through x20 were unknown, so `closure #1 (arg0, ?, ?)` forwarded
        // nothing nameable. The context is seeded as the x20 pointer with
        // no type: a capture is `context[0x10]`, never a nominal field,
        // even where the context is a captured object itself. An async
        // forwarder, a generic one, and one whose name already gave it a
        // receiver (it is then no `swiftFunction`) are left as they were.
        let hasAsyncSignature = function.layoutName.flatMap { DisassembledFunction.splitSignature($0) }?.isAsync == true
        let isAsyncBody = function.asyncFunclet != nil || metadataFunclet != nil || hasAsyncSignature
        // A merged function takes its originals' formals and then one
        // word for each constant they differed in.
        let mergedEntry = Self.mergedInputEntry(
            ordinaryEntry, name: function.analysisName ?? "", formals: Self.formalCount(of: function),
            provenArgumentCount: context.registerSummaries[function.startAddress]?.provenArgumentCount ?? 0,
            isAsync: isAsyncBody)
        let closureEntry = Self.closureContextEntry(
            mergedEntry, isForwarder: Self.isPartialApplyForwarder(function),
            isAsync: isAsyncBody,
            takesNoFormals: Self.takesNoFormals(function))
        // A class's `static`/`class` method receives the class's metadata
        // in x20, where an instance method has `self`. Its dynamic calls
        // load their vtable slots straight from it (`ldr x8, [x20, #slot];
        // blr x8`), and unseeded they were unresolved indirect calls.
        let metatypeSelf = instanceSelfTypeName != nil ? nil : Self.classMetatypeSelfType(
            of: function, classTypeIndex: context.classTypeIndex)
        let metatypeEntry = Self.classMetatypeEntry(
            closureEntry, selfType: metatypeSelf, takesNoFormals: Self.takesNoFormals(function))
        // The body itself can prove the two leading isolation words.
        let nonsendingEntry = hasAsyncEntryABI ? Self.nonsendingAsyncEntry(
            metatypeEntry.entry, symbol: function.symbol,
            provenArgumentReads: context.registerSummaries[function.startAddress]?.provenArgumentReads ?? []) : nil
        let entry = hasAsyncEntryABI
            ? nonsendingEntry ?? Self.asyncEntryParameterConvention(metatypeEntry.entry) : metatypeEntry.entry
        let selfTypeName = instanceSelfTypeName ?? (metatypeEntry.seeded ? metatypeSelf : nil)
        let fieldMap: FieldMap? = if let objcMethod, !objcMethod.isClassMethod {
            context.objcIndex.fieldMaps[objcMethod.className]
        } else if let className = objcMethod == nil ? Self.objcClassName(fromSymbol: function.symbol) : nil {
            // No binding, but the symbol names the owning class: its ivar
            // layout may still be indexed, so `self->_ivar` can be named.
            context.objcIndex.fieldMaps[className]
        } else if let valueSelf {
            valueSelf.fieldMap
        } else {
            classSelfTypeName.flatMap {
                Self.selfFieldMap(of: function, simpleName: $0, fieldMaps: context.fieldMaps)
            }
        }
        // An async funclet: layer what the async ABI fixes (x22, the awaited
        // result) over the ordinary convention, and bring the context slots the
        // chain pass proved.
        let asyncEntry = Self.asyncConvention(
            for: function, base: entry, index: context.asyncIndex, provenEntry: nonsendingEntry,
            fieldMaps: context.fieldMaps, enumCaseIndex: context.enumCaseIndex,
            classTypeIndex: context.classTypeIndex)
        let chainSlots = context.asyncChainSlots[function.startAddress] ?? [:]
        let classArguments: [Int: (type: String, map: FieldMap)] = if case .swiftFunction(let scalarArguments, _, _, _, _)? = entry {
            Self.classArguments(of: function, scalarArguments: scalarArguments, index: context.classParameterFields)
        } else {
            [:]
        }
        let classArgumentFieldMaps = classArguments.mapValues(\.map)
        // The field maps of struct parameters passed as their fields, so a
        // seeded `arg<n>.field` names its field.
        let functionArgumentFieldMaps: [Int: FieldMap] = if case .swiftFunction(_, _, _, _, let fields)? = entry, !fields.isEmpty {
            Self.swiftArgumentRegisters(
                of: function, enumCaseIndex: context.enumCaseIndex, classTypeIndex: context.classTypeIndex,
                fieldMaps: context.fieldMaps, isOpaqueExistential: isOpaqueExistential,
                isClassBoundExistential: isClassBoundExistential)?.fieldMaps ?? [:]
        } else {
            [:]
        }
        let entryHasResultBuffer = Self.permitsX8ResultABI(
            name: resolver.callTargetName(at: function.startAddress) ?? function.symbol,
            summary: context.registerSummaries[function.startAddress],
            swiftABI: context.swiftTargets.contains(function.startAddress),
            asyncABI: hasAsyncEntryABI || isResumeFunclet,
            goABI: context.goFunctions?.containsEntry(at: function.startAddress) == true
        )
        if Probe.isActive {
            let seeded = asyncEntry ?? entry
            let floatWidths = Self.entryFloatingWidths(seeded,
                argumentTypes: TypeInference.argumentTypes(of: function, classTypeIndex: context.classTypeIndex),
                objcMethod: function.objcMethod, fieldMap: fieldMap,
                argumentFieldMaps: valueSelf?.argumentFieldMaps ?? functionArgumentFieldMaps)
            Probe.inFunction(function.startAddress, function.displayName) {
                Probe.record(.entryConvention, at: function.startAddress, [
                    "convention": .label(seeded.map(Self.conventionName) ?? "none"),
                    "selfType": .name(selfTypeName ?? "none"),
                    "seeds": .object(Dictionary(uniqueKeysWithValues: ValueTracer.entrySeeds(seeded, floatWidths: floatWidths, entryHasResultBuffer: entryHasResultBuffer).map {
                        ($0.register, ProbeValue.abstractValue($0.value))
                    })),
                ])
            }
        }
        let callerProvenResult = objcMethod == nil && symbolEntry == nil && asyncEntry == nil
            && function.asyncFunclet == nil
            && !DisassembledFunction.signatureKnown(displayName: function.analysisDisplayName, objcSignature: nil)
            ? context.callerProvenResults[function.startAddress]
                // A destroying destructor returns its object whether or not
                // a caller in the image is seen to read it.
                ?? Self.destroyingDeinitResult(symbol: function.symbol, displayName: function.analysisDisplayName)
            : nil
        var enriched = enrichCallArguments(
            in: function, cfg: cfg, resolver: context.resolver, swiftTargets: context.swiftTargets,
            entry: asyncEntry ?? entry,
            entryHasResultBuffer: entryHasResultBuffer,
            fieldMap: fieldMap,
            objcFieldSyntax: objcMethod != nil || symbolEntry != nil,
            selfTypeName: selfTypeName, vtableIndex: context.vtableIndex,
            argumentFieldMaps: valueSelf?.argumentFieldMaps ?? functionArgumentFieldMaps,
            classArgumentFieldMaps: classArgumentFieldMaps,
            classArgumentTypes: classArguments.mapValues(\.type),
            enumCaseIndex: context.enumCaseIndex,
            payloadEnumIndex: context.payloadEnumIndex,
            argumentEnumTypes: Self.swiftEnumArgumentTypes(of: function, enumCaseIndex: context.enumCaseIndex),
            boolArguments: Self.swiftBoolArgumentIndices(of: function).union(
                objcMethod.flatMap { ObjCArgumentABI.parameterTypes(encoding: $0.typeEncoding, argumentCount: $0.argumentCount) }
                    .map { types in Set(types.indices.filter { types[$0] == "B" }) } ?? []),
            classTypeIndex: context.classTypeIndex,
            indirectResultUse: context.indirectResultUses[function.startAddress]
                ?? Self.indirectResultUse(of: function, cfg: cfg),
            typeFieldMaps: context.fieldMaps,
            calleeConventions: Self.calleeResultConventions(
                in: function, indirectResultUses: context.indirectResultUses,
                resolver: context.resolver, fieldMaps: context.fieldMaps,
                classTypeIndex: context.classTypeIndex,
                registerSummaries: context.registerSummaries,
                swiftTargets: context.swiftTargets,
                asyncIndex: context.asyncIndex,
                goFunctions: context.goFunctions
            ),
            asyncContextSlots: chainSlots,
            asyncSuspensions: Self.asyncSuspensionNotes(
                in: function, index: context.asyncIndex, fieldMaps: context.fieldMaps,
                enumCaseIndex: context.enumCaseIndex, classTypeIndex: context.classTypeIndex),
            asyncIndex: context.asyncIndex,
            goFunctions: context.goFunctions,
            objcIndex: context.objcIndex,
            registerSummaries: context.registerSummaries,
            selfMembers: context.selfMembers,
            callResultBanks: context.callResultBanks,
            inlinedPrefixes: inlined.prefixes,
            callerProvenResult: callerProvenResult
        )
        enriched.callerProvenResult = callerProvenResult != nil
        return enriched
    }

    /// Each `bl` or `b` to an outlined fragment the tracer can model whole,
    /// rewritten to what the fragment does there (`OutlinedFragment.plan`),
    /// and the fragment instructions the tracer runs first at each.
    ///
    /// A fragment is the function at the target when the binary names it
    /// `OUTLINED_FUNCTION_n`, or when it has no name and its body breaks the
    /// calling convention (`breaksCallingConvention`): a stripped binary
    /// keeps only the body. A named function is never inlined, however
    /// short: its call is the source's.
    private func inliningOutlinedFragments(
        in function: DisassembledFunction, context: PerFunctionContext
    ) -> (function: DisassembledFunction, prefixes: [UInt64: [Instruction]]) {
        guard !context.outlinedFragments.isEmpty else { return (function, [:]) }
        let own = Set(function.instructions.map(\.address))
        let resolver = context.resolver
        func isFragment(_ target: UInt64) -> Bool {
            guard let fragment = context.outlinedFragments[target] else { return false }
            return Self.mayInline(fragment, named: resolver.callTargetName(at: target))
        }
        var annotated: [UInt64: OutlinedFragment] = [:]
        var prefixes: [UInt64: [Instruction]] = [:]
        var changed = false
        let instructions = function.instructions.map { insn -> Instruction in
            guard insn.controlFlow == .call || insn.controlFlow == .branch,
                  let target = insn.branchTarget, !own.contains(target),
                  let fragment = context.outlinedFragments[target], isFragment(target)
            else { return insn }
            // Named as the caller's own passes name its instructions, so a
            // call the fragment makes reads like a call the caller makes.
            let named: OutlinedFragment
            if let cached = annotated[target] {
                named = cached
            } else {
                var pieces = DisassembledFunction(
                    symbol: "sub_\(String(target, radix: 16))", demangledName: nil, startAddress: target,
                    instructions: fragment.body + [fragment.terminator], source: .address)
                pieces = annotateReferences(in: pieces, resolver: resolver)
                pieces = annotateCallTargets(in: pieces, resolver: resolver)
                guard let rebuilt = OutlinedFragment(start: target, instructions: pieces.instructions) else { return insn }
                annotated[target] = rebuilt
                named = rebuilt
            }
            let name = resolver.callTargetName(at: target) ?? "sub_\(String(target, radix: 16))"
            switch fragment.plan(site: insn, reachedByCall: insn.controlFlow == .call, annotated: named,
                                 name: name, isFragment: isFragment) {
            case .declined(let reason):
                Probe.record(.outlinedFragmentDeclined, at: insn.address, [
                    "fragment": .int(Int(target)), "reason": .label(reason),
                ])
                return insn
            case .inlined(let plan):
                Probe.record(.outlinedFragmentInlined, at: insn.address, [
                    "fragment": .int(Int(target)), "kind": .label(plan.kind), "instructions": .int(plan.prefix.count + 1),
                ])
                prefixes[insn.address] = plan.prefix
                changed = true
                return plan.visible
            }
        }
        return changed ? (function.replacingInstructions(instructions), prefixes) : (function, [:])
    }

    /// LLVM's machine outliner names its fragments `OUTLINED_FUNCTION_<n>`.
    static let outlinedFragmentPrefix = "OUTLINED_FUNCTION_"

    /// Whether a call to the function `fragment` was cut from, named `name`
    /// (the resolver's name, nil when it has none), may be inlined.
    static func mayInline(_ fragment: OutlinedFragment, named name: String?) -> Bool {
        if name?.hasPrefix(outlinedFragmentPrefix) == true { return true }
        return (name == nil || name?.hasPrefix("sub_") == true) && fragment.breaksCallingConvention
    }

    /// The fragments a call may inline, once names are final: every short
    /// body is a candidate when it is decoded, but only these are ever read,
    /// and the rest held 22 MB (bodies, operands and table) through a
    /// GoodLinks `xrefs`.
    static func inlinableFragments(
        _ fragments: [UInt64: OutlinedFragment], names: [UInt64: String]
    ) -> [UInt64: OutlinedFragment] {
        fragments.filter { mayInline($0.value, named: names[$0.key]) }
    }

    // MARK: - Async funclets

    /// Only facts common to an ordinary async entry and one with two hidden
    /// isolation words. The independent FP bank and Swift's dedicated self
    /// survive; no ordinary GP formal, field, metadata or table does.
    static func asyncEntryParameterConvention(_ entry: MethodEntryConvention?) -> MethodEntryConvention? {
        func floating(_ key: String) -> Bool { (0..<8).contains { key == "v\($0)" } }
        switch entry {
        case .swiftFunction(let arguments, _, _, _, let fields):
            return .swiftFunction(scalarArguments: arguments.filter { floating($0.key) },
                argumentFields: fields.filter { floating($0.key) })
        case .swiftInstance(let arguments, _, _):
            return .swiftInstance(scalarArguments: arguments.filter { floating($0.key) })
        case .swiftValueInstance(let seeds):
            return .swiftValueInstance(seededRegisters: seeds.filter { floating($0.key) || $0.key == "x20" })
        case .objectiveC, .objectiveCInitializer, .asyncFunclet, nil:
            return nil
        }
    }

    /// The entry convention of an async function whose body proves it takes
    /// the two leading isolation words of `nonisolated(nonsending)`: its
    /// formals from x2. The mangled name is the same with and without them
    /// (SILFunctionType.cpp adds the implicit leading actor), so the name
    /// proves neither. The body does: with N formals of one general register
    /// each and nothing else in that bank, the other ABI defines x0 to
    /// x(N-1) only, and compiled code reads no register its caller left
    /// undefined. One read of xN or x(N+1) before a write leaves the prefix
    /// as the only ABI. `hidden(Int, Int) async -> Int` reads x2 and x3.
    ///
    /// Nil, keeping only what both ABIs share, unless the symbol is a
    /// free function of a module, not generic and not throwing, returning
    /// nothing or one scalar (an indirect result or a typed error takes a
    /// general register of its own), every formal is one general register
    /// in order, and the prefix leaves them all in registers. The actor
    /// words in x0 and x1 are not named. A body that reads only its first N
    /// registers proves nothing: its last formals may be unused.
    static func nonsendingAsyncEntry(
        _ ordinary: MethodEntryConvention?, symbol: String, provenArgumentReads: RegisterSet
    ) -> MethodEntryConvention? {
        guard let formals = plainAsyncScalarFormalCount(symbol: symbol), formals > 0,
              ordinary == .swiftFunction(scalarArguments: Dictionary(uniqueKeysWithValues:
                (0 ..< formals).map { ("x\($0)", $0) })),
              formals + isolationPrefixWords <= generalArgumentRegisterCount,
              let highest = provenArgumentReads.max(),
              (formals ..< formals + isolationPrefixWords).contains(highest)
        else { return nil }
        return .swiftFunction(scalarArguments: Dictionary(uniqueKeysWithValues:
            (0 ..< formals).map { ("x\($0 + isolationPrefixWords)", $0) }))
    }

    /// The implicit leading actor of a nonsending function is an optional
    /// `any Actor`: its instance and its witness table.
    static let isolationPrefixWords = 2

    /// How many formals a symbol's signature has, when it is an async free
    /// function of a module that is not generic, does not throw, and
    /// returns nothing or one scalar of the standard library.
    static func plainAsyncScalarFormalCount(symbol: String) -> Int? {
        var mangled = Substring(symbol)
        if mangled.hasPrefix("_$s") { mangled = mangled.dropFirst() }
        guard mangled.hasPrefix("$s"), let global = try? demangleAsNode(String(mangled)), global.kind == .global,
              global.children.count == 1, let declaration = global.children.first, declaration.kind == .function,
              declaration.children.first?.kind == .module,
              let typeNode = declaration.children.last, typeNode.kind == .type, typeNode.children.count == 1,
              let type = typeNode.children.first, type.kind == .functionType
        else { return nil }
        let parts = Array(type.children)
        guard parts.contains(where: { $0.kind == .asyncAnnotation }),
              parts.allSatisfy({ [.asyncAnnotation, .argumentTuple, .returnType].contains($0.kind) }),
              let arguments = parts.first(where: { $0.kind == .argumentTuple }), arguments.children.count == 1,
              let argumentType = arguments.children.first, argumentType.kind == .type,
              argumentType.children.count == 1, let formals = argumentType.children.first,
              let result = parts.first(where: { $0.kind == .returnType }), result.children.count == 1,
              let resultType = result.children.first, resultType.kind == .type, resultType.children.count == 1,
              let returned = resultType.children.first
        else { return nil }
        switch returned.kind {
        case .tuple where returned.children.isEmpty: break
        case .structure:
            let names = Array(returned.children)
            guard names.count == 2, names[0].kind == .module, names[0].text == "Swift",
                  names[1].kind == .identifier, let name = names[1].text,
                  stackWordSizes(ofParameterType: "Swift.\(name)")?.count == 1
                    || scalarFloatingWidth("Swift.\(name)") != nil
            else { return nil }
        default: return nil
        }
        return formals.kind == .tuple ? formals.children.count : 1
    }

    /// The async context and proven direct awaited result. Source GP formals
    /// have no common entry location across the two possible isolation ABIs.
    /// Resume funclets never inherit their parent's ordinary parameters.
    /// `provenEntry` is an entry's convention with its isolation prefix
    /// proven (`nonsendingAsyncEntry`), kept whole.
    static func asyncConvention(
        for function: DisassembledFunction, base: MethodEntryConvention?, index: AsyncFuncletIndex,
        provenEntry: MethodEntryConvention? = nil, fieldMaps: [String: FieldMap] = [:],
        enumCaseIndex: EnumCaseIndex = EnumCaseIndex(), classTypeIndex: ClassTypeIndex = ClassTypeIndex()
    ) -> MethodEntryConvention? {
        guard let info = function.asyncFunclet, info.parent != nil else { return nil }
        if info.isEntry {
            return .asyncFunclet(base: provenEntry ?? asyncEntryParameterConvention(base),
                                 seededRegisters: ["x22": .asyncContext])
        }
        switch info.kind {
        case .continuation:
            return .asyncFunclet(base: nil, seededRegisters: ["x22": .asyncContext])
        case .awaitReturn:
            var seeded: [String: AbstractValue] = ["x22": .asyncCalleeContext]
            if let register = awaitedResultRegister(into: function.startAddress, index: index) {
                let result = AbstractValue.awaitResult(info.ordinal)
                if register == "v0", let callee = index.suspension(into: function.startAddress)?.1.calleeName,
                   let type = swiftReturnTypeName(forDemangledName: callee), let bits = scalarFloatingWidth(type) {
                    // The awaited ABI promises only its scalar result bits.
                    seeded[register] = .unary(.floatResult(bits: bits, upperZero: bits == 64), result)
                } else {
                    seeded[register] = result
                }
            } else if let fields = awaitedResultFields(
                into: function.startAddress, index: index, fieldMaps: fieldMaps,
                enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
                // A two-word struct: each register is one field of it. A
                // Double's register promises its 64 bits and no more.
                for (register, field) in fields {
                    let value = AbstractValue.unary(.resultField(field), .awaitResult(info.ordinal))
                    seeded[register] = register.hasPrefix("v")
                        ? .unary(.floatResult(bits: 64, upperZero: true), value) : value
                }
            }
            return .asyncFunclet(base: nil, seededRegisters: seeded)
        case .unknown, nil:
            return nil
        }
    }

    /// The register (`x0` / `v0`) the awaited call that `resume` continues
    /// delivers its direct result in, or nil when the callee is unknown, void,
    /// or returns through several registers.
    static func awaitedResultRegister(into resume: UInt64, index: AsyncFuncletIndex) -> String? {
        guard let callee = awaitedDirectCallee(into: resume, index: index) else { return nil }
        switch swiftReturnRegister(forDemangledName: callee) {
        case .integer?: return "x0"
        case .floating?: return "v0"
        case nil: return nil
        }
    }

    /// The fields an awaited call delivers, by register (`x0`, `x1`, `v0`,
    /// `v1`), where its result is a struct this image lays out in full as
    /// exactly two eight-byte fields: `pair() async -> Pair`, with `Pair {
    /// a, b: UInt64 }`, resumes its caller with a in x0 and b in x1 (the
    /// direct components become the continuation's parameters,
    /// swift/lib/IRGen/GenCall.cpp). A Double takes the next v register,
    /// on its own count. No register alone is the struct.
    ///
    /// Nil for any other shape: one register or more than two, a
    /// narrower field, fields that share a word, and every callee
    /// `awaitedDirectCallee` does not admit.
    static func awaitedResultFields(
        into resume: UInt64, index: AsyncFuncletIndex, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex
    ) -> [String: String]? {
        let word = 8
        guard let callee = awaitedDirectCallee(into: resume, index: index),
              let type = swiftReturnTypeName(forDemangledName: callee),
              let map = completeValueLayout(of: type, fieldMaps: fieldMaps, classTypeIndex: classTypeIndex),
              let registers = SwiftLowering.directValueRegisters(
                  of: type, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex),
              registers.count == 2
        else { return nil }
        var fields: [String: String] = [:]
        // The two banks fill independently, in field order: `Mixed { n:
        // UInt64, d: Double }` is n in x0 and d in d0.
        var integers = 0, floats = 0
        for register in registers {
            // The register is one whole field of eight bytes.
            guard case .success(.whole(let name, _)) = map.lookup(offset: register.begin, bytes: word)
            else { return nil }
            if register.isFloat {
                fields["v\(floats)"] = name
                floats += 1
            } else {
                fields["x\(integers)"] = name
                integers += 1
            }
        }
        return fields
    }

    /// The callee an await-return funclet continues, where its direct
    /// result is delivered as its signature says.
    static func awaitedDirectCallee(into resume: UInt64, index: AsyncFuncletIndex) -> String? {
        guard let (_, suspension) = index.suspension(into: resume), !suspension.isExecutorHop,
              let callee = suspension.calleeName
        else { return nil }
        // A typed-throws callee delivers its thrown payload in the same
        // register on the error path (with x20 = 1), and both paths resume
        // here: x0 is the result or the error. Naming it the result made a
        // catch block read `onError((awaited1 + 1000))`. Plain `throws` (or
        // `throws(any Error)`) returns its error in x20 and keeps the name.
        if let thrown = DisassembledFunction.splitSignature(callee)?.thrownType,
           !["any Swift.Error", "Swift.Error", "Error", "any Error"].contains(thrown) {
            return nil
        }
        // A closure's name prints its source type, not its convention: one
        // passed where a generic function is expected is emitted at that
        // abstraction, so an async-let child `implicit closure #1 @Sendable ()
        // async -> Swift.Int in …` takes an indirect result buffer in x0
        // (`str x0, [x22, #0x10]` at its entry) and resumes its caller with
        // nothing of the Int in x0. The name's last arrow is also the
        // enclosing function's result, not the closure's.
        if callee.contains("closure #") { return nil }
        return callee
    }

    /// What to say at each suspension instruction of `function`: an executor
    /// hop, or an awaited call with the name its result gets (empty when the
    /// result is not provable, so the call renders as a bare `await`).
    static func asyncSuspensionNotes(
        in function: DisassembledFunction, index: AsyncFuncletIndex, fieldMaps: [String: FieldMap] = [:],
        enumCaseIndex: EnumCaseIndex = EnumCaseIndex(), classTypeIndex: ClassTypeIndex = ClassTypeIndex()
    ) -> [UInt64: AsyncSuspensionNote] {
        guard function.asyncFunclet != nil else { return [:] }
        var notes: [UInt64: AsyncSuspensionNote] = [:]
        for insn in function.instructions {
            guard let suspension = index.suspensions[insn.address] else { continue }
            if suspension.isExecutorHop {
                notes[insn.address] = .executorHop
            } else {
                let ordinal = index.funclets[suspension.resume]?.ordinal
                let delivered = awaitedResultRegister(into: suspension.resume, index: index) != nil
                    || awaitedResultFields(
                        into: suspension.resume, index: index, fieldMaps: fieldMaps,
                        enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) != nil
                let binding = delivered ? ordinal.map(awaitResultName) : nil
                notes[insn.address] = .awaitedCall(binding: binding)
            }
        }
        return notes
    }

    /// Whether a decode on demand produced the funclet at `address`. One
    /// that decoded to nothing, or from somewhere else, is missing: taken
    /// as present it would be a funclet with no stores, and its chain's
    /// slots would be proven from a body that was never read.
    static func isDecodedFunclet(_ instructions: [Instruction], at address: UInt64) -> Bool {
        instructions.first?.address == address
    }

    /// The funclets a filtered run must also read: every member of a chain
    /// that has a selected member, less the selected ones themselves.
    static func asyncChainDependencies(chains: [UInt64: [UInt64]], selected: Set<UInt64>) -> Set<UInt64> {
        var needed: Set<UInt64> = []
        for (entry, members) in chains {
            let chain = Set(members).union([entry])
            if !chain.isDisjoint(with: selected) { needed.formUnion(chain) }
        }
        return needed.subtracting(selected)
    }

    enum AsyncSuspensionNote {
        case executorHop
        case awaitedCall(binding: String?)
    }

    /// Resume funclet → slot offset → value definitely initialized before
    /// every entry suspension. A candidate requires a unique portable store
    /// originating in entry, definite matching transfer facts, no possible
    /// chain mutation, and a chain that suspends only through executor hops.
    /// Entry receives no seeds; its forward states preserve
    /// the temporal order of its own loads and stores. Later-funclet stores
    /// decline until their inter-funclet ordering can be independently proved.
    func asyncChainSlots(
        index: AsyncFuncletIndex, function: (UInt64) -> DisassembledFunction?,
        enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex,
        admittedClosedCaller: AsyncCheckedImage.AdmittedRegion? = nil,
        checkedAsyncImage: AsyncCheckedImage? = nil
    ) -> [UInt64: [Int: AbstractValue]] {
        func isPortable(_ value: AbstractValue) -> Bool {
            switch value {
            case .argument, .awaitResult, .immediate: return true
            case .binary(_, let lhs, let rhs): return isPortable(lhs) && isPortable(rhs)
            case .unary(_, let operand): return isPortable(operand)
            default: return false
            }
        }
        if Probe.isActive {
            for (source, transfers) in index.transfers.sorted(by: { $0.key < $1.key }) {
                for transfer in transfers {
                    guard let handoff = transfer.descriptorHandoff else { continue }
                    Probe.inFunction(source, function(source)?.displayName ?? "async handoff") {
                        Probe.record(.asyncDescriptorHandoff, at: transfer.site, [
                            "descriptor": .address(handoff.descriptor.address),
                            "entry": .address(handoff.descriptor.entry),
                            "resume": .address(transfer.resume),
                            "sizeOperand": .int(Int(handoff.descriptor.requiredContextSize)),
                            "sizeLoad": .address(handoff.sizeLoad),
                            "allocationCall": .address(handoff.allocationCall),
                            "provider": .label(handoff.allocator.libraryName),
                            "incomingPrivacy": .label("unknown")
                        ])
                    }
                }
            }
        }
        var result: [UInt64: [Int: AbstractValue]] = [:]
        // In address order: each chain records probe events, and Dictionary
        // order changes with every process.
        for (entry, chain) in index.chains.sorted(by: { $0.key < $1.key }) {
            var stores: [Int: [AbstractValue]] = [:]
            var escapedFrom: Int?
            var entryName: String?
            var entryTransferFacts: [UInt64: [Int: AbstractValue]] = [:]
            var entrySuspensions: [UInt64] = []
            for address in chain {
                guard let funclet = function(address) else {
                    escapedFrom = Int.min
                    Probe.record(.contextEscapeUnknown, at: address, ["reason": .label("missing-funclet")])
                    continue
                }
                if address == entry { entryName = funclet.displayName }
                // The entry's parameters, under the same proof the main pass uses.
                let base: MethodEntryConvention? = Self.swiftScalarArgumentRegisters(
                    of: funclet, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex
                ).map { .swiftFunction(scalarArguments: $0) }
                let convention = Self.asyncConvention(for: funclet, base: base, index: index)
                guard convention != nil else {
                    escapedFrom = Int.min
                    Probe.inFunction(funclet.startAddress, funclet.displayName) {
                        Probe.record(.contextEscapeUnknown, at: address, ["reason": .label("unknown-context-convention")])
                    }
                    continue
                }
                var tracer = ValueTracer()
                tracer.callFactsCache = callFactsCache
                tracer.entryFloatWidths = Self.entryFloatingWidths(convention,
                    argumentTypes: TypeInference.argumentTypes(of: funclet, classTypeIndex: classTypeIndex))
                if address == entry {
                    entrySuspensions = funclet.instructions.compactMap {
                        index.suspensions[$0.address] != nil ? $0.address : nil
                    }
                    tracer.asyncSlotFactBranches = Set(entrySuspensions)
                }
                let cfg = FunctionCFG(funclet)
                let analysis = tracer.analyze(funclet, entry: convention, cfg: cfg)
                if analysis.asyncUnboundedMemoryWrites {
                    escapedFrom = Int.min
                    Probe.inFunction(funclet.startAddress, funclet.displayName) {
                        Probe.record(.contextEscapeUnknown, at: funclet.startAddress,
                                     ["reason": .label("unbounded-memory-write")])
                    }
                }
                if address == entry { entryTransferFacts = analysis.asyncSlotFactsAtBranches }
                let internalAddresses = Set(funclet.instructions.map(\.address))
                var terminalBranches = Set(analysis.indirectControlFlowTargets.compactMap { address, target -> UInt64? in
                    if target == .asyncResumeParent { return address }
                    if case .address(let destination) = target, !internalAddresses.contains(destination) { return address }
                    return nil
                })
                for insn in funclet.instructions where index.suspensions[insn.address] != nil {
                    terminalBranches.insert(insn.address)
                }
                if let offset = Probe.inFunction(funclet.startAddress, funclet.displayName, {
                    AsyncContextEscapes().lowestOffset(in: funclet, terminalBranches: terminalBranches, cfg: cfg)
                }) {
                    escapedFrom = min(escapedFrom ?? offset, offset)
                }
                for (slot, values) in analysis.asyncSlotStores {
                    stores[slot, default: []] += values
                }
            }
            // The proof below is of a slot at the entry's suspensions. It
            // holds at a resume only when nothing that can reach the context
            // ran in between. An executor hop leaves the task suspended
            // until its continuation runs. An awaited callee holds this
            // context in its Parent word, a runtime wait completes into a
            // buffer its caller named, and a continuation is resumed by
            // other code: their writes are unproved, so one such transfer
            // anywhere in the chain declines every slot.
            let unprovedTransfer = chain.flatMap { index.transfers[$0] ?? [] }
                .filter { $0.kind != .executorHop }
                .min { ($0.site, $0.resume) < ($1.site, $1.resume) }
            if let unprovedTransfer {
                Probe.inFunction(entry, entryName ?? "async chain") {
                    Probe.record(.contextEscapeUnknown, at: unprovedTransfer.site,
                                 ["reason": .label("unproved-transfer-effect")])
                }
            }
            let proven = (unprovedTransfer == nil ? stores : [:]).filter { slot, _ in escapedFrom.map { slot < $0 } ?? true }
                .reduce(into: [Int: AbstractValue]()) { proven, pair in
                    let (slot, values) = pair
                    guard values.count == 1, let value = values.first, isPortable(value),
                          !entrySuspensions.isEmpty,
                          entrySuspensions.allSatisfy({ entryTransferFacts[$0]?[slot] == value })
                    else { return }
                    proven[slot] = value
                }
            // Entry uses its own forward state. Only later funclets receive
            // facts proven at every transition out of entry.
            for resume in chain where resume != entry {
                if !proven.isEmpty { result[resume] = proven }
                Probe.inFunction(resume, entryName ?? "async chain") {
                    for (offset, value) in proven.sorted(by: { $0.key < $1.key }) {
                        Probe.record(.slotProven, ["offset": .int(offset), "value": .abstractValue(value)])
                    }
                }
            }
        }
        if let admittedClosedCaller, let checkedAsyncImage,
           admittedClosedCaller.sliceDigest == checkedAsyncImage.sliceDigest,
           let scoped = AsyncClosedCallerSolver.solve(admittedClosedCaller.model),
           scoped.resume == admittedClosedCaller.resume,
           let words = Self.asyncScalarWords(scoped, index: index),
           function(scoped.resume) != nil {
            let prior = result[scoped.resume] ?? [:]
            result[scoped.resume] = Self.mergeAsyncScalarSlots(prior, with: words)
        }
        return result
    }

    static func mergeAsyncScalarSlots(
        _ prior: [Int: AbstractValue], with scoped: [Int: AbstractValue]
    ) -> [Int: AbstractValue] {
        var agreed = prior
        for (offset, value) in scoped {
            if let existing = prior[offset], existing != value {
                agreed.removeValue(forKey: offset)
            } else {
                agreed[offset] = value
            }
        }
        return agreed
    }

    static func asyncScalarWords(
        _ scoped: AsyncClosedCallerSolver.Solution, index: AsyncFuncletIndex
    ) -> [Int: AbstractValue]? {
        guard let destination = index.funclets[scoped.resume], destination.kind == .continuation,
              let owner = destination.parent
        else { return nil }
        let indexed = index.transfers.values.flatMap { $0 }.filter { $0.resume == scoped.resume }
        guard indexed.count == scoped.edges.count,
              indexed.allSatisfy({ $0.kind == .executorHop && $0.resumeKind == .continuation }),
              Set(indexed.map { AsyncClosedCallerSolver.Edge(source: $0.source, branch: $0.site) }) == scoped.edges
        else { return nil }
        var words: [Int: AbstractValue] = [:]
        for (offset, identity) in scoped.words {
            for edge in scoped.edges {
                guard let source = index.funclets[edge.source], source.parent == owner,
                      source.kind == .awaitReturn, identity.returnEntry == edge.source,
                      awaitedResultRegister(into: edge.source, index: index) == "x0",
                      let (site, _) = index.suspension(into: edge.source),
                      site == identity.callEdge.branch,
                      index.transfers[identity.callEdge.source]?.contains(where: {
                          $0.site == site && $0.resume == edge.source && $0.kind == .awaitCall
                      }) == true
                else { return nil }
                words[offset] = .awaitResult(source.ordinal)
            }
        }
        return words
    }

    /// The code sections of `machO` (`CodeSection.of`), in address order,
    /// computed once per image: streaming decodes each function separately.
    /// None for an image the decoder cannot read (`decodesCode`), so whatever
    /// reaches here without `requireDecodableCode` claims nothing.
    func codeSections(in machO: MachOFile) -> [CodeSection] {
        guard Self.decodesCode(of: machO) else { return [] }
        let key = "\(machO.url.path)#\(machO.headerStartOffset)#\(machO.headerStartOffsetInCache)"
        return codeSectionCache.value(for: key) {
            CodeSection.of(machO, functionStarts: functionStarts(of: machO))
        }
    }

    /// Decode every code section, or just the parts of them inside
    /// `[start, stop)`, in-process with Capstone, in address order.
    /// Restricting to a span is what makes `disasm --function` fast on a large
    /// binary — only the matched function's code is decoded, not the whole
    /// text section. Bytes between code sections (stubs, constants) are never
    /// decoded.
    private func decodeText(
        in machO: MachOFile, span: (start: UInt64, stop: UInt64)?, includeText: Bool = true
    ) -> [DecodedInstruction] {
        guard let engine = CapstoneEngine() else { return [] }
        var decoded: [DecodedInstruction] = []
        for section in codeSections(in: machO) {
            let lo = max(span?.start ?? section.range.lowerBound, section.range.lowerBound)
            let hi = min(span?.stop ?? section.range.upperBound, section.range.upperBound)
            guard hi > lo, let bytes = sectionBytes(address: lo, size: Int(hi - lo), in: machO) else { continue }
            decoded += engine.disassemble(bytes, address: lo, includeText: includeText)
        }
        return decoded
    }

    /// Decode `__text` (or `span`) into an ordered instruction stream carrying
    /// text, control-flow class, and branch target.
    private func capstoneInstructions(in machO: MachOFile, span: (start: UInt64, stop: UInt64)? = nil) -> [Instruction] {
        decodeText(in: machO, span: span).map(Self.instruction(decoded:))
    }

    static func instruction(decoded: DecodedInstruction) -> Instruction {
        Instruction(
            address: decoded.address,
            text: decoded.text,
            annotation: nil,
            controlFlow: decoded.controlFlow,
            branchTarget: decoded.branchTarget,
            detail: decoded.detail
        )
    }

    /// The code sections (`CodeSection`) read once, for a run that decodes
    /// them one span at a time.
    /// Each span re-read the section's bounds from the load commands and its
    /// bytes from the file, and opened its own Capstone engine: `sample` of a
    /// GoodLinks `--pseudo` run put 2,555 of 81,749 samples under
    /// `textSectionBounds` and 2,291 under `readElements`. Nil when the
    /// section's bytes do not all read, so a span decodes on its own as it
    /// did.
    final class TextSection {
        let pieces: [(address: UInt64, bytes: Data)]
        let engine: CapstoneEngine

        fileprivate init?(pieces: [(address: UInt64, bytes: Data?, size: Int)]) {
            var read: [(address: UInt64, bytes: Data)] = []
            for piece in pieces {
                guard let bytes = piece.bytes, bytes.count == piece.size else { return nil }
                read.append((piece.address, bytes))
            }
            guard let engine = CapstoneEngine() else { return nil }
            self.pieces = read
            self.engine = engine
        }

        private init(pieces: [(address: UInt64, bytes: Data)], engine: CapstoneEngine) {
            self.pieces = pieces
            self.engine = engine
        }

        /// The same bytes with an engine of its own: a Capstone handle is one
        /// thread's at a time.
        func withOwnEngine() -> TextSection? {
            CapstoneEngine().map { TextSection(pieces: pieces, engine: $0) }
        }

        /// The instructions of `[start, stop)`, clipped to the sections, as
        /// `capstoneInstructions(in:span:)` decodes them.
        func instructions(span: (start: UInt64, stop: UInt64)) -> [Instruction] {
            var decoded: [Instruction] = []
            for (address, bytes) in pieces {
                let lo = max(span.start, address)
                let hi = min(span.stop, address + UInt64(bytes.count))
                guard hi > lo else { continue }
                let first = bytes.startIndex + Int(lo - address)
                let slice = bytes[first ..< first + Int(hi - lo)]
                decoded += engine.disassemble(slice, address: lo).map(Disassembler.instruction(decoded:))
            }
            return decoded
        }
    }

    /// Every code section of `machO`, read once (see `TextSection`).
    func textSection(in machO: MachOFile) -> TextSection? {
        let sections = codeSections(in: machO)
        guard !sections.isEmpty else { return nil }
        // One mapping of the file serves every section of a standalone image.
        let mapped = machO.isLoadedFromDyldCache ? nil : try? Data(contentsOf: machO.url, options: .alwaysMapped)
        return TextSection(pieces: sections.map { section in
            let size = Int(section.range.upperBound - section.range.lowerBound)
            let address = section.range.lowerBound
            return (address, mapped.flatMap { Self.mappedSlice(of: $0, address: address, size: size, in: machO) }
                ?? sectionBytes(address: address, size: size, in: machO), size)
        })
    }

    /// A section's bytes as a slice of the mapped file, copying nothing: a
    /// whole-image run holds them throughout, and the copy (`readElements`
    /// into an array, then into `Data`) was the largest block at a GoodLinks
    /// `xrefs` peak, 20 MB, with a second 20 MB while it was made. Mapped
    /// file pages are clean, so they are not footprint. The slice keeps the
    /// file's indices. Nil when the range is not in the file.
    static func mappedSlice(of file: Data, address: UInt64, size: Int, in machO: MachOFile) -> Data? {
        guard let offset = machO.fileOffset(of: address) else { return nil }
        let start = machO.headerStartOffset + Int(offset)
        guard start >= 0, size >= 0, start <= file.count, size <= file.count - start else { return nil }
        return file[start ..< start + size]
    }

    /// Raw bytes of an arbitrary section span (`__text`, `__objc_stubs`, …).
    ///
    /// For a plain file, read through the image reader. For a dyld-cache image
    /// the code usually lives in a *different* subcache file than the image
    /// header, and MachOKit's image reader only reaches the header's subcache —
    /// so locate the subcache that maps the section's VM address and read that
    /// subcache file directly.
    func sectionBytes(address: UInt64, size: Int, in machO: MachOFile) -> Data? {
        // MachOKit keeps a full cache it finds but not the failure to find
        // one, so for a plain file every `fullCache` read re-opened the
        // file as a dyld cache: 7.4% of a GoodLinks `--pseudo` run.
        if machO.isLoadedFromDyldCache, let full = machO.fullCache,
           let fullOffset = full.fileOffset(of: address),
           let subcache = full.cache(forFileOffset: fullOffset),
           let url = full.url(forFileOffset: fullOffset),
           let localOffset = subcache.fileOffset(of: address),
           let handle = try? FileHandle(forReadingFrom: url) {
            defer { try? handle.close() }
            do {
                try handle.seek(toOffset: localOffset)
                return try handle.readDrained(upToCount: size)
            } catch {
                return nil
            }
        }
        if let bytes: [UInt8] = try? machO.readElements(
            offset: machO.resolveOffset(at: address),
            numberOfElements: size
        ) {
            return Data(bytes)
        }
        return nil
    }

    /// Add names for call targets that leave a dyld-cache image.
    ///
    /// No-op for a standalone binary (objdump already names its stubs in-text).
    /// For a cache image this is most of the difference between calls being
    /// anonymous addresses and being named.
    private func crossImageNames(
        for functions: [DisassembledFunction],
        names: [UInt64: String],
        resolver: CacheSymbolResolver?
    ) -> [UInt64: String] {
        guard resolver != nil else { return names }
        var targets = Set<UInt64>()
        for function in functions {
            collectUnnamedCallTargets(in: function.instructions, names: names, into: &targets)
        }
        return resolveCrossImageNames(targets, into: names, resolver: resolver)
    }

    /// Accumulate call/branch targets not already named, so the streaming path can
    /// gather them one function at a time instead of holding the whole image's
    /// instructions. Split out of `crossImageNames`; the two callers together
    /// reproduce its exact behaviour.
    private func collectUnnamedCallTargets(
        in instructions: [Instruction], names: [UInt64: String], into targets: inout Set<UInt64>
    ) {
        for insn in instructions
        where insn.controlFlow == .call || insn.controlFlow == .branch {
            if let target = insn.branchTarget, names[target] == nil { targets.insert(target) }
        }
    }

    /// Resolve accumulated cross-image call targets to names.
    /// The known argument count of a call target, by the name a call to it
    /// renders: an in-image or stub name, else the dyld cache's, so the
    /// whole-image and streaming paths agree.
    // ABI controls exercise this policy directly: a recovered entry signature
    // can hide an incorrect name-based fallback in the rendered caller.
    func knownArity(
        ofCallTarget target: UInt64, names: [UInt64: String], cacheSymbols: CacheSymbolResolver?,
        arcFunctions: [UInt64: RuntimeFunctionReference], abiFunctions: [UInt64: RuntimeFunctionReference] = [:],
        isFunction: (UInt64) -> Bool
    ) -> Int? {
        let name = names[target] ?? cacheSymbols?.name(forCallTarget: target).map {
            demangle($0) ?? Self.stripLeadingUnderscore($0)
        }
        guard let name else { return nil }
        if DisassembledFunction.isARCReferenceHelper(name),
           arcFunctions[target]?.permitsARCIdentity(named: name) != true,
           cacheSymbols?.arcIdentityContract(forCallTarget: target, named: name) != true { return nil }
        let namedABI: Bool
        if DisassembledFunction.isARCReferenceHelper(name) {
            namedABI = arcFunctions[target]?.permitsARCIdentity(named: name) == true
                || cacheSymbols?.arcIdentityContract(forCallTarget: target, named: name) == true
        } else {
            namedABI = abiFunctions[target]?.permitsNamedABI(named: name) == true
                || cacheSymbols?.namedABIContract(forCallTarget: target, named: name) == true
        }
        if isFunction(target), !namedABI, DisassembledFunction.knownLanguageArity(of: name) == nil { return nil }
        return DisassembledFunction.knownCArity(of: name, namedABIContract: namedABI)
    }

    private func resolveCrossImageNames(
        _ targets: Set<UInt64>, into names: [UInt64: String], resolver: CacheSymbolResolver?
    ) -> [UInt64: String] {
        guard let resolver else { return names }
        var names = names
        for target in targets {
            if let name = resolver.name(forCallTarget: target) {
                names[target] = demangle(name) ?? Self.stripLeadingUnderscore(name)
            }
        }
        return names
    }

    /// C variadic functions whose variadic arguments a printf-style format
    /// describes: the fixed parameter count and the format's position. The
    /// `_chk` forms are what `snprintf` and `sprintf` lower to at -O0
    /// (`__snprintf_chk(str, maxlen, flag, slen, format, …)`,
    /// `__sprintf_chk(str, flag, slen, format, …)`).
    static let cFormatVariadics: [String: (fixed: Int, format: Int)] = [
        "printf": (1, 0), "fprintf": (2, 1), "dprintf": (2, 1), "sprintf": (2, 1),
        "snprintf": (3, 2), "asprintf": (2, 1), "syslog": (2, 1),
        "NSLog": (1, 0), "CFStringCreateWithFormat": (3, 2),
        "__snprintf_chk": (5, 4), "__sprintf_chk": (4, 3),
    ]

    /// The type each variadic slot of a format call renders as:
    /// `Swift.Double` for a floating conversion whose slot one eight-byte
    /// store wrote with a finite normal or zero constant, so `%f` of 1.5
    /// reads `1.5`, not `0x3ff8000000000000`. Any other slot is untyped: an
    /// integer conversion, a narrower store, an unknown value, and a NaN, an
    /// infinity or a subnormal, whose shortest decimal does not say which
    /// bits were passed. Nil when no slot is a double, so the call renders
    /// as before.
    static func formatSlotTypes(
        _ kinds: [DisassembledFunction.MessageSend.FormatArgumentKind],
        values: [AbstractValue], storedBytes: [Int]
    ) -> [String]? {
        let types = kinds.enumerated().map { index, kind -> String in
            guard kind == .floating, index < values.count, index < storedBytes.count,
                  storedBytes[index] == 8, case .immediate(let bits) = values[index]
            else { return "" }
            let value = Double(bitPattern: bits)
            return value.isNormal || value.isZero ? "Swift.Double" : ""
        }
        return types.contains("Swift.Double") ? types : nil
    }

    /// Each symbolized protocol witness table (`…WP`), extended to the next
    /// symbol's address, with the conformance its demangled name states.
    private func witnessTables(in machO: MachOFile) -> [(range: Range<UInt64>, conformance: String)] {
        let prefix = "protocol witness table for "
        // `compactMap`: an N_ABS symbol is a constant, and one with bit 63 set
        // (`_swiftImmortalRefCount` in libswiftCore) reads as a negative offset.
        let starts = Set(machO.symbols.compactMap { UInt64(exactly: $0.offset) }).sorted()
        var tables: [(range: Range<UInt64>, conformance: String)] = []
        for symbol in machO.symbols where symbol.name.hasSuffix("WP") {
            guard let start = UInt64(exactly: symbol.offset), let name = demangle(symbol.name),
                  name.hasPrefix(prefix)
            else { continue }
            var low = 0, high = starts.count
            while low < high {
                let mid = (low + high) / 2
                if starts[mid] <= start { low = mid + 1 } else { high = mid }
            }
            guard low < starts.count else { continue }
            tables.append((start ..< starts[low], String(name.dropFirst(prefix.count))))
        }
        return tables.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// Every protocol descriptor (`…Mp`) and method descriptor (`…Tq`)
    /// symbol the image defines, demangled, by address: what names a
    /// protocol requirement a witness table slot holds. An address with two
    /// such symbols keeps both, and names neither.
    private func protocolDescriptorSymbols(in machO: MachOFile) -> [UInt64: [String]] {
        var symbols: [UInt64: [String]] = [:]
        for symbol in machO.symbols where symbol.name.hasSuffix("Mp") || symbol.name.hasSuffix("Tq") {
            guard symbol.offset > 0, let name = demangle(symbol.name) else { continue }
            symbols[UInt64(symbol.offset), default: []].append(name)
        }
        return symbols
    }

    /// The name a reference to a folded address takes: `sub_<addr>`, as its
    /// heading, unless every candidate demangles to one name (and so one
    /// signature), which then stands. Nil leaves the symbol's own name.
    static func foldedTargetName(
        at address: UInt64, candidates: [String], demangle: (String) -> String?
    ) -> String? {
        let distinct = Set(candidates.map { demangle($0) ?? stripLeadingUnderscore($0) })
        return distinct.count > 1 ? "sub_\(String(address, radix: 16))" : nil
    }

    private static func stripLeadingUnderscore(_ symbol: String) -> String {
        symbol.hasPrefix("_") ? String(symbol.dropFirst()) : symbol
    }

    /// `stub address → objc_msgSend$selector` for this image's selector stubs.
    func objcStubNames(in machO: MachOFile) -> [UInt64: String] {
        let selectors = ObjCSelectors.selectorTable(in: machO).bySelref
        guard !selectors.isEmpty, let engine = CapstoneEngine() else { return [:] }
        // The messenger is libobjc's `objc_msgSend`, by its binding: in the
        // slot a stub loads, or behind the symbol stub it branches to.
        func isMessenger(_ reference: RuntimeFunctionReference) -> Bool {
            reference.symbolName == "objc_msgSend"
                && ["/usr/lib/libobjc.A.dylib", "/usr/lib/libobjc.dylib"].contains(reference.libraryName)
        }
        let fixups = ChainedFixupTable()
        let messengerStubs = Set(validatedFunctionReferences(in: machO, permits: isMessenger).keys)
        return ObjCSelectors.stubNames(in: machO, selectors: selectors, isMessengerSlot: { slot in
            guard let offset = machO.fileOffset(of: slot) else { return false }
            return fixups.validatedFunctionReference(at: UInt64(offset), in: machO).map(isMessenger) == true
        }, isMessengerStub: messengerStubs.contains) { address, size in
            guard let bytes = sectionBytes(address: address, size: size, in: machO) else { return [] }
            return engine.disassemble(bytes, address: address).map { decoded in
                Instruction(
                    address: decoded.address, text: decoded.text, annotation: nil,
                    controlFlow: decoded.controlFlow, branchTarget: decoded.branchTarget,
                    detail: decoded.detail
                )
            }
        }
    }

    /// Classic `__stubs` address → imported symbol. These symbols are not
    /// function definitions and therefore never appear in `symbolLabels`, but
    /// naming them is essential for recognizing runtime tail calls such as
    /// `objc_autoreleaseReturnValue` and `objc_setProperty_nonatomic_copy`.
    private func symbolStubNames(in machO: MachOFile) -> [UInt64: String] {
        symbolStubSymbols(in: machO).mapValues { raw in demangle(raw) ?? Self.stripLeadingUnderscore(raw) }
    }

    /// Symbol stubs whose import is a Swift function. objdump's listing names
    /// the import behind a stub (`symbol stub for: _$s…`), which is how a call
    /// was known to follow the Swift convention; Capstone's text has no such
    /// comment. On every in-process path, a call to an imported Swift method
    /// lost its `self:` (`Hasher._combine(self: local_68)` became
    /// `_combine()`), and a filtered run disagreed with the full listing.
    private func swiftStubAddresses(in machO: MachOFile) -> Set<UInt64> {
        Set(symbolStubSymbols(in: machO).compactMap { Self.isSwiftMangled($0.value) ? $0.key : nil })
    }

    /// Stub address → the raw symbol of the import it jumps to.
    private func symbolStubSymbols(in machO: MachOFile) -> [UInt64: String] {
        symbolStubReferences(in: machO).mapValues(\.name)
    }

    /// A name alone does not distinguish a local definition from an import.
    /// Keep the raw nlist record until a consumer has checked that origin.
    private func symbolStubReferences(in machO: MachOFile) -> [UInt64: MachOFile.Symbol] {
        guard let table = machO.indirectSymbols else { return [:] }
        let indirect = Array(table)
        let symbols = Array(machO.symbols)
        var symbolsByStub: [UInt64: MachOFile.Symbol] = [:]

        for section in machO.sections where section.flags.type == .symbol_stubs {
            guard let first = section.indirectSymbolIndex,
                  let count = section.numberOfIndirectSymbols,
                  count > 0, first >= 0, first + count <= indirect.count
            else { continue }
            // The stride from the stubs themselves: Go's linker writes 6 as
            // its 12-byte stubs' size, and dividing by that count named every
            // stub from the eleventh on after another (`clock_gettime`'s stub
            // read `fcntl`). Only an unrecognised shape keeps the header's.
            let stubSize = Self.stubStride(at: UInt64(section.address), in: machO, bytes: sectionBytes)
                ?? section.size / count
            guard stubSize > 0 else { continue }
            let stubs = min(count, section.size / stubSize)

            for slot in 0..<stubs {
                guard let symbolIndex = indirect[first + slot].index,
                      symbols.indices.contains(symbolIndex)
                else { continue }
                let symbol = symbols[symbolIndex]
                guard !symbol.name.isEmpty else { continue }
                let address = UInt64(section.address + slot * stubSize)
                symbolsByStub[address] = symbol
            }
        }
        return symbolsByStub
    }

    /// The size of an arm64 import stub, read from the first one: `adrp;
    /// ldr; br` is 12 bytes, arm64e's `adrp; add; ldr; braa` 16. Nil for any
    /// other shape.
    static func stubStride(
        at address: UInt64, in machO: MachOFile, bytes: (UInt64, Int, MachOFile) -> Data?
    ) -> Int? {
        guard let data = bytes(address, 16, machO), let engine = CapstoneEngine() else { return nil }
        let ids = engine.disassemble(data, address: address).compactMap { $0.detail?.id }
        guard ids.count >= 3, ids[0] == AARCH64_INS_ADRP else { return nil }
        if ids[1] == AARCH64_INS_LDR, ids[2] == AARCH64_INS_BR { return 12 }
        if ids.count == 4, ids[1] == AARCH64_INS_ADD, ids[2] == AARCH64_INS_LDR,
           ids[3] == AARCH64_INS_BRAA || ids[3] == AARCH64_INS_BRAAZ { return 16 }
        return nil
    }

    /// Whether `symbol` is an enum's type metadata, or with `accessor` its
    /// metadata accessor. The mangling spells the nominal kind
    /// (swift/docs/ABI/Mangling.rst: `O` an enum, `V` a struct, `C` a
    /// class), so `$s7EnumKit6SignalOMa` is an enum's accessor and
    /// `$sSiN`, `$ss23_ContiguousArrayStorageCMa` are not. Anything that
    /// does not demangle to exactly that entity is no evidence.
    static func namesEnumMetadata(_ symbol: String, accessor: Bool) -> Bool {
        let mangled = symbol.hasPrefix("_$s") ? String(symbol.dropFirst()) : symbol
        guard mangled.hasPrefix("$s"), let global = try? demangleAsNode(mangled), global.kind == .global,
              global.children.count == 1, let entity = global.children.first,
              accessor ? entity.kind == .typeMetadataAccessFunction : entity.kind == .typeMetadata,
              entity.children.count == 1, let type = entity.children.first, type.kind == .type,
              type.children.count == 1, let nominal = type.children.first
        else { return false }
        return nominal.kind == .enum || nominal.kind == .boundGenericEnum
    }

    struct ImportedFunctionReference: Sendable, Equatable {
        let rawSymbol: String
        let libraryName: String

        /// Compiler/native ABI reference: one formal String followed by the
        /// two ordinary receiver words; no context self in x20.
        var isStringHasPrefix: Bool {
            Disassembler.stripLeadingUnderscore(rawSymbol) == "$sSS9hasPrefixySbSSF"
                && ["/usr/lib/swift/libswiftCore.dylib", "@rpath/libswiftCore.dylib"].contains(libraryName)
        }

        /// Whether the system ships the library this import binds to. Each
        /// of those is built with library evolution, so a struct or enum of
        /// one is frozen as `SDKFrozenTypes` lists it or else resilient, and
        /// a resilient value's `self` always travels by address in x20. A
        /// library the program brings (`@rpath/…`, `@loader_path/…`, a path
        /// anywhere else) is built either way, and its import does not say.
        var isSystemLibrary: Bool {
            let library = NonThrowingABIProviders.canonicalLibrary(libraryName)
            return library.hasPrefix("/usr/lib/") || library.hasPrefix("/System/")
        }
    }

    private func importedStubFunctions(in machO: MachOFile) -> [UInt64: ImportedFunctionReference] {
        guard !machO.isLoadedFromDyldCache else { return [:] }
        var imported: [UInt64: ImportedFunctionReference] = [:]
        for (address, symbol) in symbolStubReferences(in: machO) {
            guard let flags = symbol.nlist.flags, flags.stab == nil, flags.contains(.ext),
                  flags.type == .undf, symbol.offset == 0,
                  let description = symbol.nlist.symbolDescription, description.libraryOrdinalType == nil,
                  let library = Self.externalLibraryName(ordinal: Int(description.libraryOrdinal), in: machO)
            else { continue }
            imported[address] = ImportedFunctionReference(rawSymbol: symbol.name, libraryName: library)
        }
        return imported
    }

    /// Positive ordinary two-level ordinals only: self, flat lookup, weak
    /// lookup and cache-relative ordinals do not identify an external provider.
    private static func externalLibraryName(ordinal: Int, in machO: MachOFile) -> String? {
        guard !machO.isLoadedFromDyldCache, machO.header.flags.contains(.twolevel),
              !machO.header.flags.contains(.force_flat), ordinal > 0 else { return nil }
        let dependencies = machO.dependencies
        guard dependencies.indices.contains(ordinal - 1) else { return nil }
        let dependency = dependencies[ordinal - 1]
        if case .weakLoad = dependency.type { return nil }
        guard !dependency.useFlags.contains(.weak_link) else { return nil }
        return dependency.dylib.name
    }

    /// Exact ARC imports, with their two-level providers retained. Local
    /// definitions use their bodies; an install name does not prove behavior.
    private func arcFunctionReferences(in machO: MachOFile) -> [UInt64: RuntimeFunctionReference] {
        validatedFunctionReferences(in: machO) { $0.permitsARCIdentity(named: $0.symbolName) }
    }

    private func nonThrowingABIFunctionReferences(in machO: MachOFile) -> [UInt64: RuntimeFunctionReference] {
        validatedFunctionReferences(in: machO) { $0.permitsNonThrowingABI(named: $0.symbolName) }
    }

    private func validatedFunctionReferences(
        in machO: MachOFile, permits: (RuntimeFunctionReference) -> Bool
    ) -> [UInt64: RuntimeFunctionReference] {
        validatedFunctionBindings(in: machO, permits: permits).mapValues(\.reference)
    }

    private func validatedFunctionBindings(
        in machO: MachOFile, permits: (RuntimeFunctionReference) -> Bool
    ) -> [UInt64: AsyncCheckedImage.Binding] {
        guard !machO.isLoadedFromDyldCache else { return [:] }
        let candidates = symbolStubReferences(in: machO)
        guard !candidates.isEmpty, let engine = CapstoneEngine() else { return [:] }
        let bindings = ChainedFixupTable()
        let sections = machO.sections.filter { $0.flags.type == .symbol_stubs }
        var references: [UInt64: AsyncCheckedImage.Binding] = [:]
        for (address, symbol) in candidates {
            guard let flags = symbol.nlist.flags, flags.stab == nil, flags.contains(.ext),
                  flags.type == .undf, symbol.offset == 0,
                  let description = symbol.nlist.symbolDescription, description.libraryOrdinalType == nil,
                  description.isDisjoint(with: [.weak_ref, .ref_to_weak]),
                  let library = Self.externalLibraryName(ordinal: Int(description.libraryOrdinal), in: machO)
            else { continue }
            let reference = RuntimeFunctionReference(rawSymbol: symbol.name, libraryName: library)
            guard permits(reference) else { continue }
            guard let section = sections.first(where: {
                UInt64($0.address) <= address && address - UInt64($0.address) < UInt64($0.size)
            }), let count = section.numberOfIndirectSymbols, count > 0,
                  [12, 16].contains(section.size / count),
                  let bytes = sectionBytes(address: address, size: section.size / count, in: machO)
            else { continue }
            let instructions = engine.disassemble(bytes, address: address).map {
                Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                            branchTarget: $0.branchTarget, detail: $0.detail)
            }
            guard let slot = RuntimeFunctionReference.pointerSlot(in: instructions, startingAt: address),
                  let offset = machO.fileOffset(of: slot),
                  bindings.validatedFunctionReference(at: UInt64(offset), in: machO) == reference,
                  bindings.islandAuthenticates(instructions, slot: slot, fileOffset: UInt64(offset), in: machO)
            else { continue }
            references[address] = .init(stub: address, pointerFileOffset: UInt64(offset),
                                        libraryOrdinal: Int(description.libraryOrdinal), reference: reference)
        }
        return references
    }

    /// Explicit startup-candidate route. The runtime-effect layer consumes
    /// this result only after checking its configuration against sliceDigest.
    /// No placement in the hints-only census and no hypothesis based on nameOf.
    func checkedAsyncImage(in machO: MachOFile) -> AsyncCheckedImage? {
        let fixups = ChainedFixupTable()
        return AsyncCheckedImage.extract(from: machO, bindFunctions: {
            self.validatedFunctionBindings(in: machO) { _ in true }
        }, isVoidMetadataSlot: { offset in
            guard let reference = fixups.importedFunction(at: UInt64(offset), in: machO),
                  reference.rawSymbol == "_$sytN"
            else { return false }
            return ["/usr/lib/swift/libswiftCore.dylib", "@rpath/libswiftCore.dylib"].contains(reference.libraryName)
        }, strongImportedDataAt: { offset in
            guard let reference = fixups.importedFunction(at: UInt64(offset), in: machO) else { return nil }
            return RuntimeFunctionReference(rawSymbol: reference.rawSymbol, libraryName: reference.libraryName)
        }, rebasedTargets: {
            guard let base = machO.preferredLoadAddress else { return [] }
            return Set(fixups.allRebases(in: machO).values.compactMap { offset in
                let (target, overflow) = base.addingReportingOverflow(offset)
                return overflow ? nil : target
            })
        }, decode: { address, starts in
            self.decodeFunction(at: address, boundaries: starts, in: machO)
        })
    }

    /// The address a symbol defined in a section names. An absolute symbol
    /// (`N_ABS`) is a constant, not an address: pixman's NEON assembly sets
    /// `mask_bpp_shift` to -1, whose conversion trapped every disassembly of
    /// Emacs's and KiCad's libpixman, and one whose value happens to equal a
    /// code address would name a function it has nothing to do with.
    static func sectionAddress(of symbol: MachOFile.Symbol) -> UInt64? {
        guard symbol.nlist.flags?.type == .sect else { return nil }
        return UInt64(exactly: symbol.offset)
    }

    /// Function labels from the symbol table: `__text`-range defined symbols,
    /// keyed by VM address. Present even in dyld-cache images (exports), and a
    /// no-op when the symbol table is stripped.
    private func symbolLabels(in machO: MachOFile) -> [UInt64: String] {
        // Restrict to the code sections so a defined-symbol's offset that maps
        // outside code (a mis-typed symbol) can't mislabel a function.
        let sections = codeSections(in: machO)
        guard !sections.isEmpty else { return [:] }

        // MachOKit's `Symbol.offset` is the nlist `n_value` — for a defined
        // symbol that's its (unslid) VM address, the same space as instruction
        // addresses and LC_FUNCTION_STARTS. (Undefined symbols have n_value 0,
        // which the __text-range filter drops.)
        var labels: [UInt64: String] = [:]
        for symbol in machO.symbols where !symbol.name.isEmpty {
            guard let address = Self.sectionAddress(of: symbol) else { continue }
            if CodeSection.containing(address, in: sections) != nil, labels[address] == nil {
                labels[address] = symbol.name
            }
        }
        // Either spelling of a function and its own witness can come first.
        for (address, symbols) in symbolsSharingAddresses(in: machO, sections: sections) {
            if let function = Self.functionBehindOwnWitnesses(symbols, demangle: { self.demangle($0) }) {
                labels[address] = function
            }
        }
        goLabels(in: machO, adding: &labels)
        return labels
    }

    /// The one function `symbols` describe, when every other symbol is that
    /// function's own witness: `One.hash(into:)` and `protocol witness for
    /// Hashable.hash(into:) in conformance One` share a body because the
    /// witness is the function, with nothing to adapt. That is one function
    /// described twice, not a fold, as a class method and its own witness
    /// are in `MetadataSymbolizer`. The witness has to name the same member
    /// with the same signature: `ImplS.y()` folded with the witness for
    /// `Impl2.x()` is two functions.
    static func functionBehindOwnWitnesses(_ symbols: [String], demangle: (String) -> String?) -> String? {
        let witnessSuffix = "TW"
        let functions = symbols.filter { !$0.hasSuffix(witnessSuffix) }
        guard functions.count == 1, functions.count < symbols.count, let function = demangle(functions[0]) else { return nil }
        let prefix = "protocol witness for ", conformanceMarker = " in conformance "
        for symbol in symbols where symbol.hasSuffix(witnessSuffix) {
            guard let witness = demangle(symbol), witness.hasPrefix(prefix),
                  let marker = witness.range(of: conformanceMarker),
                  let separator = witness.range(of: " : ", range: marker.upperBound ..< witness.endIndex),
                  let module = witness.range(of: " in ", range: separator.upperBound ..< witness.endIndex)
            else { return nil }
            var requirement = witness[witness.index(witness.startIndex, offsetBy: prefix.count) ..< marker.lowerBound]
            let isStatic = requirement.hasPrefix("static ")
            if isStatic { requirement = requirement.dropFirst("static ".count) }
            let proto = witness[separator.upperBound ..< module.lowerBound] + "."
            guard requirement.hasPrefix(proto) else { return nil }
            let member = requirement.dropFirst(proto.count)
            let type = witness[marker.upperBound ..< separator.lowerBound]
            guard function == (isStatic ? "static " : "") + type + "." + member else { return nil }
        }
        return functions[0]
    }

    /// Addresses in `__text` that two or more *distinct* symbols name.
    ///
    /// The release linker folds byte-identical function bodies onto one address
    /// (`ld -icf`, on by default for Mach-O release builds): outlined value
    /// witnesses, generic specializations, reabstraction thunks, and the many
    /// trivial getters/destructors that compile to a bare `ret` all collapse
    /// together under their separate mangled names. Nothing in a mangled name
    /// records the merge, so the demangler prints a confident, specific name for
    /// each — every one correct for at most one of the folded declarations.
    /// Naming the address after whichever symbol the table happens to list first
    /// (what `symbolLabels` does) silently misattributes the rest, so callers use
    /// this to decline instead. Value is the distinct names, sorted for
    /// determinism. Measured at 17% of `__text` symbols in one small `-O` fixture.
    /// Metadata that names one address once per owner is a fold the symbol
    /// table cannot show in a stripped binary. A symbol label, where there is
    /// one, already decided the address, so only unlabeled ones are added.
    /// The bodies of helpers IRGen emits privately into every image
    /// (lib/IRGen/MetadataRequest.cpp, GenExistential.cpp), as
    /// `normalizedBody` prints them: a direct branch's target relative to
    /// the function's start, and a call or tail branch through a stub as
    /// the stub's name. A stripped binary leaves them unnamed, and they are
    /// among its most-called functions. The boxed-existential helpers take
    /// the container's metadata from +0x18 whatever its witness-table count,
    /// so one body serves `…_existential_0`, `_1` and the rest, and the name
    /// leaves the count out. GoodLinks calls
    /// `__swift_instantiateConcreteTypeFromMangledNameV2` from 14,770 places
    /// and the boxed-existential projection from 2,077. Taken
    /// from the symbols of the fixtures, -O and -Onone; bodies shorter than
    /// eight instructions (the `memcpy` value witnesses, a lone `ret`) are
    /// left out, since many functions share them.
    static let helperShapes: [(name: String, body: [String])] = [
        // The pre-V2 helpers, which an image built by an older toolchain
        // carries (the swift-syntax dylibs in Xcode 27's toolchain: 818 of
        // their 5,434 unnamed direct calls): a negative cached word is a
        // relative mangled-name reference, resolved and cached.
        ("__swift_instantiateConcreteTypeFromMangledName", [
            "mov x8, x0",
            "ldr x0, [x0]",
            "tbnz x0, #0x3f, +0x10",
            "ret",
            "stp x20, x19, [sp, #-0x20]!",
            "stp x29, x30, [sp, #0x10]",
            "add x29, sp, #0x10",
            "neg x1, x0, asr #32",
            "add x0, x8, w0, sxtw",
            "mov x19, x8",
            "mov x2, #0",
            "mov x3, #0",
            "bl <swift_getTypeByMangledNameInContext2>",
            "str x0, [x19]",
            "ldp x29, x30, [sp, #0x10]",
            "ldp x20, x19, [sp], #0x20",
            "ret",
        ]),
        ("__swift_instantiateConcreteTypeFromMangledNameAbstract", [
            "mov x8, x0",
            "ldr x0, [x0]",
            "tbnz x0, #0x3f, +0x10",
            "ret",
            "stp x20, x19, [sp, #-0x20]!",
            "stp x29, x30, [sp, #0x10]",
            "add x29, sp, #0x10",
            "neg x2, x0, asr #32",
            "add x1, x8, w0, sxtw",
            "mov x19, x8",
            "mov w0, #0xff",
            "mov x3, #0",
            "mov x4, #0",
            "bl <swift_getTypeByMangledNameInContextInMetadataState2>",
            "str x0, [x19]",
            "ldp x29, x30, [sp, #0x10]",
            "ldp x20, x19, [sp], #0x20",
            "ret",
        ]),
        ("__swift_allocate_boxed_opaque_existential", [
            "ldr x8, [x0, #0x18]",
            "ldur x9, [x8, #-8]",
            "ldrb w9, [x9, #0x52]",
            "tbz w9, #1, +0x38",
            "stp x20, x19, [sp, #-0x20]!",
            "stp x29, x30, [sp, #0x10]",
            "add x29, sp, #0x10",
            "mov x19, x0",
            "mov x0, x8",
            "bl <swift_allocBox>",
            "str x0, [x19]",
            "mov x0, x1",
            "ldp x29, x30, [sp, #0x10]",
            "ldp x20, x19, [sp], #0x20",
            "ret",
        ]),
        ("__swift_destroy_boxed_opaque_existential", [
            "ldr x1, [x0, #0x18]",
            "ldur x8, [x1, #-8]",
            "ldrb w9, [x8, #0x52]",
            "tbnz w9, #1, +0x18",
            "ldr x2, [x8, #8]",
            "br x2",
            "ldr x0, [x0]",
            "b <swift_release>",
        ]),
        ("__swift_destroy_boxed_opaque_existential", [
            "sub sp, sp, #0x20",
            "stp x29, x30, [sp, #0x10]",
            "add x29, sp, #0x10",
            "str x0, [sp]",
            "ldr x8, [x0, #0x18]",
            "str x8, [sp, #8]",
            "ldur x8, [x8, #-8]",
            "ldr w8, [x8, #0x50]",
            "tbnz w8, #0x11, +0x48",
            "b +0x28",
            "ldr x1, [sp, #8]",
            "ldr x0, [sp]",
            "ldur x8, [x1, #-8]",
            "ldr x8, [x8, #8]",
            "blr x8",
            "ldp x29, x30, [sp, #0x10]",
            "add sp, sp, #0x20",
            "ret",
            "ldr x8, [sp]",
            "ldr x0, [x8]",
            "bl <swift_release>",
            "ldp x29, x30, [sp, #0x10]",
            "add sp, sp, #0x20",
            "ret",
        ]),
        ("__swift_instantiateConcreteTypeFromMangledNameV2", [
            "stp x20, x19, [sp, #-0x20]!",
            "stp x29, x30, [sp, #0x10]",
            "add x29, sp, #0x10",
            "mov x19, x0",
            "ldr x0, [x0]",
            "and x8, x0, #1",
            "cmp x0, #0",
            "ccmp x8, #0, #0, ne",
            "b.eq +0x44",
            "ldr x9, [x1]",
            "asr x8, x9, #32",
            "add x0, x1, w9, sxtw",
            "mov x1, x8",
            "mov x2, #0",
            "mov x3, #0",
            "bl <swift_getTypeByMangledNameInContext2>",
            "str x0, [x19]",
            "ldp x29, x30, [sp, #0x10]",
            "ldp x20, x19, [sp], #0x20",
            "ret",
        ]),
        ("__swift_instantiateConcreteTypeFromMangledNameV2", [
            "stp x20, x19, [sp, #-0x20]!",
            "stp x29, x30, [sp, #0x10]",
            "add x29, sp, #0x10",
            "mov x19, x0",
            "ldr x0, [x0]",
            "and x8, x0, #1",
            "cmp x0, #0",
            "ccmp x8, #0, #0, ne",
            "b.eq +0x44",
            "ldr x9, [x1]",
            "asr x8, x9, #32",
            "add x0, x1, w9, sxtw",
            "mov x1, x8",
            "mov x2, #0",
            "mov x3, #0",
            "bl <swift_getTypeByMangledNameInContext>",
            "str x0, [x19]",
            "ldp x29, x30, [sp, #0x10]",
            "ldp x20, x19, [sp], #0x20",
            "ret",
        ]),
        ("__swift_instantiateConcreteTypeFromMangledNameV2", [
            "stp x20, x19, [sp, #-0x20]!",
            "stp x29, x30, [sp, #0x10]",
            "add x29, sp, #0x10",
            "mov x19, x0",
            "ldr x0, [x0]",
            "cbz x0, +0x1c",
            "tbz w0, #0, +0x3c",
            "ldr x9, [x1]",
            "asr x8, x9, #32",
            "add x0, x1, w9, sxtw",
            "mov x1, x8",
            "mov x2, #0",
            "mov x3, #0",
            "bl <swift_getTypeByMangledNameInContext2>",
            "str x0, [x19]",
            "ldp x29, x30, [sp, #0x10]",
            "ldp x20, x19, [sp], #0x20",
            "ret",
        ]),
        ("__swift_instantiateConcreteTypeFromMangledNameV2", [
            "stp x20, x19, [sp, #-0x20]!",
            "stp x29, x30, [sp, #0x10]",
            "add x29, sp, #0x10",
            "mov x19, x0",
            "ldr x0, [x0]",
            "cbz x0, +0x1c",
            "tbz w0, #0, +0x3c",
            "ldr x9, [x1]",
            "asr x8, x9, #32",
            "add x0, x1, w9, sxtw",
            "mov x1, x8",
            "mov x2, #0",
            "mov x3, #0",
            "bl <swift_getTypeByMangledNameInContext>",
            "str x0, [x19]",
            "ldp x29, x30, [sp, #0x10]",
            "ldp x20, x19, [sp], #0x20",
            "ret",
        ]),
        ("__swift_instantiateGenericMetadata", [
            "sub sp, sp, #0x30",
            "stp x29, x30, [sp, #0x20]",
            "add x29, sp, #0x20",
            "stp x1, x2, [sp, #8]",
            "str x3, [sp, #0x18]",
            "add x1, sp, #8",
            "mov x2, x4",
            "bl <swift_getGenericMetadata>",
            "ldp x29, x30, [sp, #0x20]",
            "add sp, sp, #0x30",
            "ret",
        ]),
        ("__swift_instantiateGenericMetadata", [
            "sub sp, sp, #0x30",
            "stp x29, x30, [sp, #0x20]",
            "add x29, sp, #0x20",
            "mov x9, x1",
            "mov x8, x2",
            "mov x2, x4",
            "add x1, sp, #8",
            "str x9, [sp, #8]",
            "str x8, [sp, #0x10]",
            "str x3, [sp, #0x18]",
            "bl <swift_getGenericMetadata>",
            "ldp x29, x30, [sp, #0x20]",
            "add sp, sp, #0x30",
            "ret",
        ]),
        ("__swift_project_boxed_opaque_existential", [
            "ldur x8, [x1, #-8]",
            "ldr w8, [x8, #0x50]",
            "tbz w8, #0x11, +0x20",
            "ldr x9, [x0]",
            "and x8, x8, #0xff",
            "add x10, x8, #0x10",
            "bic x8, x10, x8",
            "add x0, x9, x8",
            "ret",
        ]),
        ("__swift_project_boxed_opaque_existential", [
            "sub sp, sp, #0x10",
            "str x0, [sp]",
            "ldur x8, [x1, #-8]",
            "ldr w8, [x8, #0x50]",
            "str x8, [sp, #8]",
            "tbnz w8, #0x11, +0x28",
            "b +0x1c",
            "ldr x0, [sp]",
            "add sp, sp, #0x10",
            "ret",
            "ldr x9, [sp, #8]",
            "ldr x8, [sp]",
            "ldr x8, [x8]",
            "and x10, x9, #0xff",
            "add x9, x10, #0x10",
            "bic x9, x9, x10",
            "add x0, x8, x9",
            "add sp, sp, #0x10",
            "ret",
        ]),
    ]
    static let mangledNameMetadataHelperName = "__swift_instantiateConcreteTypeFromMangledNameV2"
    static let helperShapeNames = Set(helperShapes.map(\.name))

    /// A body as `helperShapes` spells it.
    static func normalizedBody(_ instructions: [Instruction], start: UInt64, stubs: [UInt64: String]) -> [String] {
        instructions.map { insn in
            let fields = insn.text.split(whereSeparator: \.isWhitespace)
            let mnemonic = fields.first.map(String.init) ?? ""
            if let target = insn.branchTarget {
                if let stub = stubs[target], insn.controlFlow == .call || insn.controlFlow == .branch {
                    return "\(mnemonic) <\(stub)>"
                }
                if insn.controlFlow == .branch || insn.controlFlow == .conditionalBranch {
                    var operands = fields.dropFirst().joined(separator: " ").components(separatedBy: ", ")
                    operands[operands.count - 1] = "+0x" + String(target &- start, radix: 16)
                    return mnemonic + " " + operands.joined(separator: ", ")
                }
            }
            return fields.joined(separator: " ")
        }
    }

    struct RecognizedHelpers {
        var names: [UInt64: String] = [:]
        var boxedExistentialProjections: Set<UInt64> = []
    }

    /// Names remain a fallback for unnamed bodies. A projection's memory
    /// contract also checks named candidates: a symbol is not that proof.
    func recognizedHelpers(
        in machO: MachOFile, boundaries: [UInt64], labels: [UInt64: String]
    ) -> RecognizedHelpers {
        let byLength = Dictionary(grouping: Self.helperShapes, by: { UInt64($0.body.count * 4) })
        let stubs = symbolStubNames(in: machO)
        let sections = codeSections(in: machO)
        var result = RecognizedHelpers()
        for (index, start) in boundaries.enumerated() {
            let namedProjection = labels[start].map {
                Self.stripLeadingUnderscore($0).hasPrefix("__swift_project_boxed_opaque_existential")
            } ?? false
            guard labels[start] == nil || namedProjection else { continue }
            guard let section = CodeSection.containing(start, in: sections) else { continue }
            let stop = min(index + 1 < boundaries.count ? boundaries[index + 1] : section.range.upperBound,
                           section.range.upperBound)
            // A function may be padded to the next boundary.
            for (length, shapes) in byLength where stop - start >= length && stop - start < length + 16 {
                let body = Self.normalizedBody(
                    capstoneInstructions(in: machO, span: (start, start + length)), start: start, stubs: stubs)
                if let shape = shapes.first(where: { $0.body == body }) {
                    if labels[start] == nil { result.names[start] = shape.name }
                    if shape.name == "__swift_project_boxed_opaque_existential" {
                        result.boxedExistentialProjections.insert(start)
                    }
                }
            }
        }
        return result
    }

    /// Presentation names are still added only where no symbol names the body.
    func recognizedHelperNames(
        in machO: MachOFile, boundaries: [UInt64], labels: [UInt64: String]
    ) -> [UInt64: String] {
        recognizedHelpers(in: machO, boundaries: boundaries, labels: labels).names
    }

    static func mergeMetadataFolds(
        _ folds: [UInt64: [String]], into folded: inout [UInt64: [String]], labels: [UInt64: String]
    ) {
        for (address, candidates) in folds where labels[address] == nil && folded[address] == nil {
            folded[address] = candidates
        }
    }

    private func foldedSymbolAddresses(in machO: MachOFile) -> [UInt64: [String]] {
        let sections = codeSections(in: machO)
        guard !sections.isEmpty else { return [:] }
        return symbolsSharingAddresses(in: machO, sections: sections).filter {
            Self.functionBehindOwnWitnesses($0.value, demangle: { self.demangle($0) }) == nil
        }
    }

    /// Every code address two or more distinct symbols name, sorted.
    private func symbolsSharingAddresses(in machO: MachOFile, sections: [CodeSection]) -> [UInt64: [String]] {
        var namesByAddress: [UInt64: Set<String>] = [:]
        for symbol in machO.symbols where !symbol.name.isEmpty {
            guard let address = Self.sectionAddress(of: symbol),
                  CodeSection.containing(address, in: sections) != nil else { continue }
            namesByAddress[address, default: []].insert(symbol.name)
        }
        return namesByAddress
            .filter { $0.value.count >= 2 }
            .mapValues { $0.sorted() }
    }

    /// Named addresses a stripped image can no longer show are not folded.
    ///
    /// `foldedSymbolAddresses` sees a fold only while two symbols survive,
    /// and `MetadataSymbolizer` only while two owners have records. Strip
    /// takes the rest: `sf_O.s.exe` called `sf.K.method()` at a body that is
    /// also a closure-propagated specialization of `closureUser`, because
    /// `K.other()` was the one name left there. Strip shows as a function
    /// start with no symbol and no local symbol in code. Either alone says
    /// nothing: an unstripped image can hold an unlabeled start, and a
    /// dylib of exports never had a local. An image that keeps its locals
    /// keeps every partner, so nothing is suspected there.
    ///
    /// The result maps an address to the name it would have been credited
    /// with. Headings keep that name, true of the body, and a reference
    /// declines as it does at a proven fold. A consumer that knows the owner
    /// it came through (a vtable slot) still picks it from the candidates.
    private func foldSuspects(
        in machO: MachOFile, labels: [UInt64: String], metadataNames: [UInt64: String],
        folded: [UInt64: [String]], objcIndex: ObjCMetadataIndex
    ) -> [UInt64: [String]] {
        let sections = codeSections(in: machO)
        guard functionStarts(of: machO).contains(where: { labels[$0] == nil }),
              !machO.symbols.contains(where: { symbol in
                  symbol.nlist.flags?.contains(.ext) == false && !symbol.name.isEmpty
                      && Self.sectionAddress(of: symbol).map { CodeSection.containing($0, in: sections) != nil } == true
              })
        else { return [:] }
        var claims = labels
        for (address, name) in metadataNames where labels[address] == nil && !Self.helperShapeNames.contains(name) {
            claims[address] = name
        }
        var suspects: [UInt64: [String]] = [:]
        // Reads code words only, by address, through `sectionBytes`: no
        // metadata and no relative pointer. Additive to the reads being
        // rerouted in `FileBackedRanges` and the metadata indexes.
        var window: (start: UInt64, bytes: Data) = (0, Data())
        for address in claims.keys.sorted() where folded[address] == nil && objcIndex.binding(for: address) == nil {
            if address < window.start || address + 4 > window.start + UInt64(window.bytes.count)
                || (address + UInt64(TrivialBody.wordCount * 4) > window.start + UInt64(window.bytes.count)
                    && window.bytes.count == Self.codeWindowSize) {
                // A read past the end of the file fails whole, so stop at the section's end.
                guard let end = CodeSection.containing(address, in: sections)?.range.upperBound else { continue }
                let length = min(UInt64(Self.codeWindowSize), end - address)
                window = (address, sectionBytes(address: address, size: Int(length), in: machO) ?? Data())
            }
            let offset = Int(address - window.start)
            let available = min(TrivialBody.wordCount, (window.bytes.count - offset) / 4)
            let words = window.bytes.withUnsafeBytes { bytes in
                (0 ..< max(available, 0)).map {
                    UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offset + $0 * 4, as: UInt32.self))
                }
            }
            if TrivialBody.matches(words), let name = claims[address] { suspects[address] = [name] }
        }
        return suspects
    }

    /// `foldSuspects` reads code in windows of this size: a few reads for a
    /// whole image, without holding its `__text`.
    private static let codeWindowSize = 1 << 20

    // MARK: - Segmentation

    /// Keep the Go data row, but exclude it from executable analysis only
    /// when the next streaming boundary agrees with the table's end.
    static func streamingGoBoundaries(
        _ boundaries: [UInt64], dataSpans: [UInt64: (end: UInt64, name: String)]
    ) -> (data: [UInt64: (end: UInt64, name: String)], callable: Set<UInt64>) {
        var data: [UInt64: (end: UInt64, name: String)] = [:]
        if !dataSpans.isEmpty {
            for (start, next) in zip(boundaries, boundaries.dropFirst()) {
                if let span = dataSpans[start], span.end == next { data[start] = span }
            }
        }
        return (data, Set(boundaries).subtracting(data.keys))
    }

    private static func applyGoDataLabels(
        _ spans: [UInt64: (end: UInt64, name: String)],
        labels: inout [UInt64: String], folded: inout [UInt64: [String]]
    ) {
        for (start, span) in spans {
            folded[start] = nil
            labels[start] = "_" + span.name
        }
    }

    private func segment(
        _ instructions: [Instruction],
        boundaries: Set<UInt64>,
        labelByAddress: [UInt64: String],
        foldedByAddress: [UInt64: [String]],
        metadataNames: [UInt64: String],
        objcIndex: ObjCMetadataIndex,
        in machO: MachOFile,
        emitsUndecodedSpans: Bool = false,
        sortedBoundaries: [UInt64]? = nil,
        dataSpans: [UInt64: (end: UInt64, name: String)] = [:]
    ) -> [DisassembledFunction] {
        var functions: [DisassembledFunction] = []
        var current: [Instruction] = []
        // A span a function table lists but whose bytes are data (Go's
        // build ID) keeps its name and boundary and loses its "instructions";
        // the two symbols at its address (`go:buildid`, `runtime.text`, a
        // marker) are no identical-code fold.
        let instructions = dataSpans.isEmpty ? instructions : instructions.filter { insn in
            !dataSpans.contains { insn.address >= $0.key && insn.address < $0.value.end }
        }
        var labelByAddress = labelByAddress, foldedByAddress = foldedByAddress
        Self.applyGoDataLabels(dataSpans, labels: &labelByAddress, folded: &foldedByAddress)
        // Decoded one span at a time, a data span is a span with nothing.
        if instructions.isEmpty, let only = dataSpans.keys.first, dataSpans.count == 1 {
            return [makeFunction(start: only, instructions: [], labelByAddress: labelByAddress,
                                 foldedByAddress: foldedByAddress, metadataNames: metadataNames,
                                 objcIndex: objcIndex, in: machO)]
        }
        var start: UInt64 = instructions.first?.address ?? 0

        func flush() {
            guard !current.isEmpty else { return }
            functions.append(makeFunction(start: start, instructions: current,
                                           labelByAddress: labelByAddress,
                                           foldedByAddress: foldedByAddress,
                                           metadataNames: metadataNames,
                                           objcIndex: objcIndex, in: machO))
            current = []
        }

        // A boundary cuts a function wherever it falls, on an instruction or
        // between two: a start whose first word does not decode (a table in
        // `__text` that LC_FUNCTION_STARTS marks) still begins its function
        // there. Cut only at decoded addresses, AGX's table at 0x24ae3fc70
        // ran on from the function before it, and a filtered run named it
        // `sub_24ae3fc74`. The function holding an instruction starts at the
        // last boundary at or below it.
        let sorted = sortedBoundaries ?? boundaries.sorted()
        var next = 0
        // A caller decoding one span at a time passes the boundaries
        // sorted once, and the walk starts at the last boundary at or below
        // the first instruction: the earlier ones are crossed with no
        // instruction between them, which only a whole decode reports.
        if sortedBoundaries != nil, !emitsUndecodedSpans, let first = instructions.first?.address {
            var low = 0, high = sorted.count
            while low < high {
                let mid = (low + high) / 2
                if sorted[mid] <= first { low = mid + 1 } else { high = mid }
            }
            next = max(low - 1, 0)
        }
        for insn in instructions {
            var crossed: UInt64?
            while next < sorted.count, sorted[next] <= insn.address {
                // A boundary passed with no instruction of its own before
                // the next one marks a span that is not code. Only a whole
                // decode knows that; a filtered one skips other functions.
                if let passed = crossed, emitsUndecodedSpans || dataSpans[passed] != nil {
                    flush()
                    functions.append(makeFunction(start: passed, instructions: [],
                                                  labelByAddress: labelByAddress,
                                                  foldedByAddress: foldedByAddress,
                                                  metadataNames: metadataNames,
                                                  objcIndex: objcIndex, in: machO))
                }
                crossed = sorted[next]
                next += 1
            }
            if let crossed {
                flush()
                start = crossed
            } else if current.isEmpty {
                start = insn.address
            }
            current.append(insn)
        }
        flush()
        return functions
    }

    private func makeFunction(
        start: UInt64,
        instructions: [Instruction],
        labelByAddress: [UInt64: String],
        foldedByAddress: [UInt64: [String]],
        metadataNames: [UInt64: String],
        objcIndex: ObjCMetadataIndex,
        in machO: MachOFile
    ) -> DisassembledFunction {
        let subName = "sub_\(String(start, radix: 16))"
        let objcMethod = objcIndex.binding(for: start)
        // Identical code folding: the symbol table lists several distinct symbols
        // at this address, so attributing any one of them misnames the rest.
        // Decline — render `sub_<addr>` and carry the candidates. A bound ObjC IMP
        // (below) is runtime-authoritative for a real source identity, so it still
        // wins over the fold.
        if objcMethod == nil, let folded = foldedByAddress[start] {
            return DisassembledFunction(
                symbol: subName,
                demangledName: nil,
                startAddress: start,
                instructions: instructions,
                source: .foldedSymbols,
                foldedCandidates: folded
            )
        }
        if let rawLabel = labelByAddress[start] {
            return DisassembledFunction(
                symbol: rawLabel,
                // Runtime metadata is authoritative about an ObjC thunk's
                // source-level identity; keep the raw Swift/C symbol below it.
                demangledName: objcMethod?.displayName ?? demangle(rawLabel).map { demangleCache.presentation(of: $0) },
                startAddress: start,
                instructions: instructions,
                source: .symbol,
                objcMethod: objcMethod,
                semanticName: objcMethod == nil ? demangle(rawLabel) : nil
            )
        }
        if let objcMethod {
            return DisassembledFunction(
                symbol: subName,
                demangledName: objcMethod.displayName,
                startAddress: start,
                instructions: instructions,
                source: .objcMetadata,
                objcMethod: objcMethod
            )
        }
        if let metaName = metadataNames[start] {
            let isHelper = Self.helperShapeNames.contains(metaName)
            return DisassembledFunction(
                symbol: subName,
                demangledName: isHelper ? metaName : demangleCache.presentation(of: metaName),
                startAddress: start,
                instructions: instructions,
                source: isHelper ? .helperShape : .metadata,
                semanticName: metaName
            )
        }
        return DisassembledFunction(
            symbol: subName,
            demangledName: nil,
            startAddress: start,
            instructions: instructions,
            source: .address,
            boundary: recordedStarts(of: machO).contains(start) ? .functionStarts : .decodeStart
        )
    }

    /// The addresses LC_FUNCTION_STARTS lists. A Go image's table is not
    /// among them: its entries all have names, so none reaches this question.
    private func recordedStarts(of machO: MachOFile) -> Set<UInt64> {
        let key = "\(machO.url.path)#\(machO.headerStartOffset)#\(machO.headerStartOffsetInCache)"
        return boundaryCache.value(for: key) {
            Set((machO.functionStarts.map(Array.init) ?? []).map { UInt64($0.offset) })
        }
    }

    /// Says so on stderr when nothing can be trusted to
    /// separate this image's functions: no LC_FUNCTION_STARTS, no Go table,
    /// and code its symbols leave unmarked. `clang -Wl,-no_function_starts`
    /// then `strip` gave one function where the source has three, silently.
    func warnOfUnreliableBoundaries(in machO: MachOFile) {
        guard let warning = boundaryWarning(in: machO) else { return }
        FileHandle.standardError.write(Data(warning.utf8))
    }

    /// The warning `warnOfUnreliableBoundaries` prints, or nil. A table
    /// whose entries all lie outside the code marks nothing: a damaged
    /// LC_FUNCTION_STARTS (one entry far past the image) left a stripped
    /// executable decoding as one function, with no warning, because the
    /// table was not empty.
    func boundaryWarning(in machO: MachOFile) -> String? {
        let starts = functionStarts(of: machO)
        let sections = codeSections(in: machO)
        guard !starts.contains(where: { start in sections.contains { $0.range.contains(start) } }),
              let unmarked = unmarkedEntry(in: machO)
        else { return nil }
        let table = starts.isEmpty
            ? "no LC_FUNCTION_STARTS"
            : "LC_FUNCTION_STARTS lists no address inside the code"
        return """
            warning: \(table), and symbols do not mark every function: code at \
            0x\(String(unmarked, radix: 16)) is a call target or follows a return, with no boundary. \
            Functions may be merged, so read each body as possibly several.

            """
    }

    /// The first address with evidence of a function no boundary marks, or
    /// nil. Evidence, not a boundary: a direct call's target, or code after a
    /// return that nothing branches to, which a jump table can also reach.
    /// Decoded in pieces, and a call target ends the scan, so a stripped
    /// image costs little and Electron's 140 MB of `__text` is never held.
    func unmarkedEntry(in machO: MachOFile) -> UInt64? {
        guard let engine = CapstoneEngine() else { return nil }
        let sections = codeSections(in: machO)
        var boundaries = Set(symbolLabels(in: machO).keys)
        boundaries.formUnion(ObjCMetadataIndex.build(in: machO).addresses)
        boundaries.formUnion(sections.map(\.range.lowerBound))
        var scan = UnmarkedEntryScan(boundaries: boundaries, sections: sections)
        let piece: UInt64 = 1 << 20
        for section in sections {
            var low = section.range.lowerBound
            while low < section.range.upperBound {
                let high = min(low + piece, section.range.upperBound)
                defer { low = high }
                guard let bytes = sectionBytes(address: low, size: Int(high - low), in: machO) else { continue }
                if let target = scan.read(engine.disassemble(bytes, address: low)) { return target }
            }
        }
        return scan.finish()
    }

    // MARK: - Data sources

    /// How many function boundaries the binary itself declares, from
    /// `LC_FUNCTION_STARTS`.
    ///
    /// This is the independent oracle for recovery *completeness*: the linker
    /// emits it, it survives stripping, and it is computed without decoding a
    /// single instruction — so it cannot be wrong for the same reason a decoder
    /// is wrong. Recovering far fewer functions than this is evidence of silent
    /// truncation, which is the failure mode that reads exactly like a valid
    /// answer. Callers should compare and say so.
    ///
    /// Zero means the load command is absent (some cache images), not that the
    /// binary has no functions — an absent oracle proves nothing either way.
    public func declaredFunctionCount(in machO: MachOFile) -> Int {
        functionStarts(of: machO).count
    }

    /// LC_FUNCTION_STARTS as dyld reads it: deltas from `__TEXT`'s address,
    /// ending at the first zero. MachOKit's iterator reads past it, through
    /// the zero padding, each zero another start at the previous address. In
    /// an image that lists starts that only repeats the last one, but an
    /// image with none (`nocode.c`: no code, an 8-byte list of zeros)
    /// came back with one start at `__TEXT`'s base, which is the Mach-O
    /// header: a whole decode found no instruction where that start promised
    /// a function and threw `parsedNothing`, "a parser defect, not an empty
    /// binary", for a binary that is empty.
    static func linkerFunctionStarts(of machO: MachOFile) -> [UInt64] {
        guard let starts = machO.functionStarts else { return [] }
        var previous = machO.segments.first { $0.segmentName == "__TEXT" }.map { UInt64($0.virtualMemoryAddress) }
        var addresses: [UInt64] = []
        for entry in starts {
            let address = UInt64(entry.offset)
            if address == previous { break }
            addresses.append(address)
            previous = address
        }
        return addresses
    }

    /// VM addresses of every function start from LC_FUNCTION_STARTS, **deduped**.
    ///
    /// The load command is a ULEB128 list of *deltas*, zero-padded to alignment.
    /// Each padding byte decodes as a delta of zero, which reads as "another
    /// function at the same address as the last one", so the raw list ends in a
    /// run of repeats. Measured on the fixtures: 453 raw vs 449 distinct, 182 vs
    /// 176, 172 vs 171 — and the distinct count matches `dyld_info
    /// -function_starts` exactly in every case.
    ///
    /// This matters because the count is used as the **oracle** for recovery
    /// completeness (`declaredFunctionCount`), so an inflated denominator makes
    /// the coverage warning compare against a number the binary does not
    /// actually declare and prints a wrong figure in the `parsedNothing`
    /// diagnostic. The boundary callers were always unaffected — they wrap this
    /// in a `Set` — so deduping here changes counts only.
    ///
    /// A Go image adds its runtime's function table (`GoFunctionTable`),
    /// which its internal linker writes in place of LC_FUNCTION_STARTS.
    func functionStarts(of machO: MachOFile) -> [UInt64] {
        var seen: Set<UInt64> = []
        var starts = Self.linkerFunctionStarts(of: machO).filter { seen.insert($0).inserted }
        for entry in goFunctions(in: machO)?.entries ?? [] where seen.insert(entry.address).inserted {
            starts.append(entry.address)
        }
        return starts
    }

    /// The image's Go function table, read once per run.
    func goFunctions(in machO: MachOFile) -> GoFunctionTable? {
        let key = "\(machO.url.path)#\(machO.headerStartOffset)#\(machO.headerStartOffsetInCache)"
        return goFunctionCache.value(for: key) {
            GoFunctionTable.read(machO) { self.sectionBytes(address: $0, size: $1, in: machO) }
        }
    }

    /// Names from the Go function table, spelled as the symbol table of an
    /// unstripped Go image spells them (`_main.scale`), for addresses no
    /// symbol names.
    private func goLabels(in machO: MachOFile, adding labels: inout [UInt64: String]) {
        for entry in goFunctions(in: machO)?.entries ?? [] where labels[entry.address] == nil {
            labels[entry.address] = "_" + entry.name
        }
    }

    /// objdump's instruction stream and symbol labels. Its text (gigabytes on a
    /// large app) is released on return, before the Capstone decode.
    ///
    /// An empty parse is cross-checked against independent binary evidence
    /// before it is believed. `LC_FUNCTION_STARTS` is emitted by the linker and
    /// survives stripping, so it is an oracle the disassembler cannot talk
    /// itself out of. Returning [] here unconditionally is what let a
    /// leading-whitespace parse bug masquerade as "no functions" on every
    /// low-based dylib.
    /// The first line in which llvm-objdump says the input itself is wrong:
    /// a range or bounds complaint, or an error or warning line. Nil when it
    /// said nothing of the kind.
    static func objdumpComplaint(stdout: String, stderr: String) -> String? {
        let lines = (stderr + "\n" + stdout).split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        return lines.first { line in
            let lower = line.lowercased()
            return lower.contains("outside valid range") || lower.contains("truncated") || lower.contains("malformed")
                || lower.hasPrefix("error") || lower.hasPrefix("warning") || lower.contains(": error:")
                || lower.contains(": warning:")
        }
    }

    private func objdumpInstructions(
        _ args: [String], machO: MachOFile
    ) throws -> (instructions: [Instruction], labels: [UInt64: String]) {
        let result = try Shell.xcrun("llvm-objdump", args)
        guard result.status == 0 else {
            throw DisassembleError.toolFailed(result.stderr.isEmpty ? result.stdout : result.stderr)
        }
        var (parsed, labelByAddress) = parseObjdump(result.stdout)
        // Sections named with `--section` follow `__text` in the listing.
        if zip(parsed, parsed.dropFirst()).contains(where: { $0.address >= $1.address }) {
            parsed.sort { $0.address < $1.address }
        }
        if parsed.isEmpty {
            let knownStarts = functionStarts(of: machO).count
            guard knownStarts == 0 else {
                throw DisassembleError.parsedNothing(
                    lines: result.stdout.split(separator: "\n").count,
                    knownStarts: knownStarts,
                    toolReport: Self.objdumpComplaint(stdout: result.stdout, stderr: result.stderr)
                )
            }
        }
        return (parsed, labelByAddress)
    }

    /// Attach Capstone's control-flow class, branch target and detail to each
    /// objdump instruction at an address Capstone decoded.
    ///
    /// Capstone's output is strictly ascending, so a binary search finds each
    /// address; an address-keyed dictionary over the whole image held a
    /// second copy of every decoded instruction (Fiery Feeds: 3.2 GB before
    /// the decode, past 7.8 GB two seconds into it). The text is objdump's,
    /// so Capstone's is not built.
    private func attachCapstoneControlFlow(to instructions: inout [Instruction], in machO: MachOFile) {
        let decoded = decodeText(in: machO, span: nil, includeText: false)
        for index in instructions.indices {
            let insn = instructions[index]
            var low = 0, high = decoded.count
            while low < high {
                let mid = (low + high) / 2
                if decoded[mid].address < insn.address { low = mid + 1 } else { high = mid }
            }
            guard low < decoded.count, decoded[low].address == insn.address else {
                Probe.record(.decodeUnmatched, at: insn.address, ["text": .name(insn.text)])
                continue
            }
            let match = decoded[low]
            instructions[index] = Instruction(
                address: insn.address, text: insn.text, annotation: insn.annotation,
                controlFlow: match.controlFlow, branchTarget: match.branchTarget,
                detail: match.detail
            )
        }
    }

    /// The `[start, stop)` ranges of every function whose raw symbol or demangled
    /// name contains `filter` — computed *without* disassembling (from
    /// `LC_FUNCTION_STARTS`, the symbol table, and Swift-metadata names).
    /// Adjacent matches (gap < 64 KB) are coalesced so a cluster is one decode.
    /// A filtered disasm decodes only these ranges instead of all of `__text`.
    /// The `[start, stop)` spans of the functions `instructions` call directly
    /// (by `bl`, or a tail `b`, to a known function boundary) that `covered` does not already
    /// include. One level only: the callee facts a caller's analysis needs are
    /// about the callee's own body, not the callee's callees.
    private func calleeRanges(
        of instructions: [Instruction],
        excluding covered: [(start: UInt64, stop: UInt64)],
        in machO: MachOFile,
        objcIndex: ObjCMetadataIndex
    ) -> [(start: UInt64, stop: UInt64)] {
        var boundarySet = Set(functionStarts(of: machO))
        boundarySet.formUnion(symbolLabels(in: machO).keys)
        boundarySet.formUnion(objcIndex.addresses)
        let boundaries = boundarySet.sorted()
        let sections = codeSections(in: machO)
        var targets = Set<UInt64>()
        // A tail branch to a function start is a call too: its callee's body
        // bounds the arguments it renders (`b bump` after `printf`).
        for insn in instructions where insn.controlFlow == .call || insn.controlFlow == .branch {
            guard let target = insn.branchTarget, boundarySet.contains(target),
                  CodeSection.containing(target, in: sections) != nil,
                  !covered.contains(where: { $0.start <= target && target < $0.stop })
            else { continue }
            targets.insert(target)
        }
        return targets.sorted().map { start in
            let end = CodeSection.containing(start, in: sections)!.range.upperBound
            let next = boundaries.firstIndex(of: start).map { $0 + 1 }
            let stop = min(next.flatMap { $0 < boundaries.count ? boundaries[$0] : nil } ?? end, end)
            return (start, stop)
        }
    }

    private func matchedRanges(
        filter: String,
        in machO: MachOFile,
        objcIndex: ObjCMetadataIndex
    ) async -> [(start: UInt64, stop: UInt64)] {
        let needle = filter.lowercased()
        let labels = symbolLabels(in: machO)
        var boundarySet = Set(functionStarts(of: machO))
        boundarySet.formUnion(labels.keys)
        boundarySet.formUnion(objcIndex.addresses)
        let boundaries = boundarySet.sorted()
        guard !boundaries.isEmpty else { return [] }

        // Metadata names, on the same gate `assemble` uses, so a match against a
        // metadata-named (stripped) function still finds its range.
        let unlabeled = boundarySet.subtracting(labels.keys)
        var metadataNames: [UInt64: String] = [:]
        if Double(unlabeled.count) > Double(max(boundarySet.count, 1)) * 0.25 {
            metadataNames = MetadataSymbolizer().functionNames(in: machO).unique
        }
        metadataNames.merge(recognizedHelperNames(in: machO, boundaries: boundaries, labels: labels)) { a, _ in a }

        let sections = codeSections(in: machO)

        // Async funclet chains, decoded from the funclets' own spans only. A
        // nameless resume funclet is matched by the title it will be given
        // (`resume #N of <parent>`), and a matched async function brings its
        // whole chain: the resume funclets are the rest of its body.
        let stubNames = symbolStubNames(in: machO)
        func nameOf(_ address: UInt64) -> String? {
            labels[address].flatMap { self.demangle($0) } ?? metadataNames[address] ?? stubNames[address]
        }
        let asyncIndex = asyncFuncletIndex(
            in: machO, boundaries: boundarySet,
            instructions: { self.decodeFunction(at: $0, boundaries: boundaries, in: machO) },
            nameOf: nameOf
        )

        let folded = foldedSymbolAddresses(in: machO)
        // Matching demangles every label and folded symbol, one at a time: 57%
        // of a 47 s filtered query on a 3.7M-instruction app. Demangling is a
        // pure function of the symbol and the cache is thread-safe, so the
        // cache is filled across the cores first; the match below reads it.
        let symbols = Array(Set(labels.values).union(folded.values.joined()))
        Parallel.forEach(symbols) { _ = self.demangle($0) }
        func matches(_ start: UInt64) -> Bool {
            let symbol = labels[start] ?? "sub_\(String(start, radix: 16))"
            if symbol.lowercased().contains(needle) { return true }
            if (folded[start] ?? []).contains(where: { candidate in
                candidate.lowercased().contains(needle)
                    || (demangle(candidate).map { matchesName($0, needle: needle) } ?? false)
            }) {
                return true
            }
            if let objc = objcIndex.binding(for: start),
               objc.displayName.lowercased().contains(needle)
                || objc.signature.lowercased().contains(needle)
                || objc.typeEncoding.lowercased().contains(needle) {
                return true
            }
            let demangled = labels[start].flatMap { demangle($0) } ?? metadataNames[start]
            if demangled.map({ matchesName($0, needle: needle) }) == true { return true }
            if labels[start] == nil, metadataNames[start] == nil,
               let info = asyncIndex.info(for: start, parentName: nameOf),
               !info.isEntry, let parentName = info.parentName {
                return "resume #\(info.ordinal) of \(parentName)".lowercased().contains(needle)
            }
            return false
        }

        var selected: Set<UInt64>
        if let address = Self.filterAddress(needle) {
            // The function whose span holds the address.
            guard let index = boundaries.lastIndex(where: { $0 <= address }),
                  let end = CodeSection.containing(boundaries[index], in: sections)?.range.upperBound,
                  address < min(index + 1 < boundaries.count ? boundaries[index + 1] : end, end)
            else { return [] }
            selected = [boundaries[index]]
        } else {
            selected = Set(boundaries.filter(matches))
        }
        guard !selected.isEmpty else { return [] }
        for start in selected {
            if let chain = asyncIndex.chains[start] { selected.formUnion(chain) }
        }

        var ranges: [(start: UInt64, stop: UInt64)] = []
        for (index, start) in boundaries.enumerated() where selected.contains(start) {
            guard let end = CodeSection.containing(start, in: sections)?.range.upperBound else { continue }
            let stop = min(index + 1 < boundaries.count ? boundaries[index + 1] : end, end)
            if let last = ranges.last, start <= last.stop + 0x10000 {
                ranges[ranges.count - 1].stop = max(last.stop, stop)
            } else {
                ranges.append((start, stop))
            }
        }
        return ranges
    }

    // MARK: - Operand reference resolution

    /// Known target addresses → display names: every recovered function start,
    /// imported/ObjC selector stubs, and Swift type descriptors. Used to resolve
    /// adrp/add operand targets and to name direct call/tail-call targets.
    private func referenceIndex(
        functions: [DisassembledFunction],
        labelByAddress: [UInt64: String],
        metadataNames: [UInt64: String],
        objcIndex: ObjCMetadataIndex,
        foldedByAddress: [UInt64: [String]],
        foldSuspects: [UInt64: [String]],
        in machO: MachOFile
    ) -> [UInt64: String] {
        var names: [UInt64: String] = [:]
        // Keep the whole image's lightweight symbol/metadata index even when a
        // filtered disassembly decoded only one function. Its direct and
        // indirect calls can still target any other known function.
        //
        // A folded address is named as its heading is, `sub_<addr>`: every
        // symbol there is correct for at most one of the folded functions, and
        // a call names its callee from here and lays out its arguments from
        // that callee's signature. `callPair()`, which is
        // `pairPlus((3, 2.5), 4)`, rendered as a call to whichever symbol the
        // table listed, and `b.plus(6)` lost `self` to `pairPlus`'s layout.
        // The address stays a named target, so every call graph edge survives.
        // A consumer that knows the owner it reached the address through
        // picks from `foldedCandidates` instead: a vtable dispatch on self
        // (`name(at:ownedBy:)`) or a load from a conformance's witness
        // table (`witnessName(at:loadedFrom:)`). Candidates that all
        // demangle to one name name the same function, so that name stands;
        // so does a bound ObjC IMP, as in `makeFunction`.
        for (address, symbol) in labelByAddress {
            names[address] = objcIndex.binding(for: address)?.displayName
                ?? demangle(symbol)
                ?? Self.stripLeadingUnderscore(symbol)
        }
        for (address, name) in metadataNames where names[address] == nil {
            names[address] = name
        }
        for (address, candidates) in foldedByAddress where objcIndex.binding(for: address) == nil {
            if let name = Self.foldedTargetName(at: address, candidates: candidates, demangle: { self.demangle($0) }) {
                names[address] = name
            }
        }
        // A body short enough to be shared keeps its heading, which is true
        // of the body, but a reference does not know which function it meant.
        for address in foldSuspects.keys {
            names[address] = "sub_\(String(address, radix: 16))"
        }
        for address in objcIndex.addresses where names[address] == nil {
            names[address] = objcIndex.binding(for: address)?.displayName
        }
        for function in functions where names[function.startAddress] == nil {
            names[function.startAddress] = function.analysisDisplayName
        }
        for (address, name) in symbolStubNames(in: machO) where names[address] == nil {
            names[address] = name
        }
        // Selector stubs live in __objc_stubs, outside __text, so they are never
        // recovered as functions — without this every message send is a call to
        // an unnamed address.
        for (address, name) in objcStubNames(in: machO) where names[address] == nil {
            names[address] = name
        }
        for type in UnrecordedTypes.all(in: machO) {
            let offset: Int
            let name: String?
            switch type {
            case .enum(let model): offset = model.descriptor.offset; name = try? model.descriptor.name(in: machO.context)
            case .struct(let model): offset = model.descriptor.offset; name = try? model.descriptor.name(in: machO.context)
            case .class(let model): offset = model.descriptor.offset; name = try? model.descriptor.name(in: machO.context)
            }
            if let name, let address = machO.imageAddress(ofOffset: offset) {
                names[address] = "type descriptor for \(name)"
            }
        }
        return names
    }

    /// Walk a function's instructions tracking `adrp` page registers, and when a
    /// following `add`/`ldr` forms a concrete target, annotate it (if objdump
    /// left it bare) with a resolved name.
    private func annotateReferences(
        in function: DisassembledFunction,
        resolver: ReferenceResolver
    ) -> DisassembledFunction {
        var pageByRegister: [String: UInt64] = [:]
        var updated: [Instruction] = []
        updated.reserveCapacity(function.instructions.count)

        for insn in function.instructions {
            if let (register, page) = parseAdrp(insn.text) {
                pageByRegister[register] = page
                updated.append(insn)
                continue
            }

            // Only annotate operands objdump left without a comment of its own.
            if insn.annotation == nil, !insn.text.contains(";"),
               let (base, immediate) = parsePageOffset(insn.text),
               let page = pageByRegister[base],
               let name = resolver.reference(at: page &+ immediate) {
                updated.append(Instruction(
                    address: insn.address, text: insn.text, annotation: name,
                    controlFlow: insn.controlFlow, branchTarget: insn.branchTarget,
                    detail: insn.detail
                ))
            } else {
                updated.append(insn)
            }

            // The written (first-operand) register no longer holds an adrp page.
            // Clearing it keeps a stale page from being reused on a later op
            // (conservative: at worst we miss an annotation, never invent one).
            if let written = firstRegister(insn.text) {
                pageByRegister[written] = nil
            }
        }

        return function.replacingInstructionPayload(updated)
    }

    /// Annotate direct call/branch instructions with their resolved target
    /// name (`→ Type.method`). objdump already names file-mode calls in the
    /// instruction text (via stubs); this fills the in-process (Capstone) path,
    /// where the operand is a bare `#0x…` address — so calls to another function
    /// in the same image read by name and flow into `--pseudo`.
    /// A `b` to the function's own entry is the edge of a loop the CFG
    /// already draws, not a call: Go's stack-growth prologue (`cmp sp, x16;
    /// b.ls` to `bl runtime.morestack_noctxt; b main.main`) rendered as
    /// `while (sp <=ᵁ x16) { runtime.morestack_noctxt(); main.main() }`,
    /// the loop and a call for one branch. The branch keeps its target and
    /// loses only the callee.
    static func droppingSelfBranchCallees(_ function: DisassembledFunction) -> DisassembledFunction {
        guard function.instructions.contains(where: {
            $0.controlFlow == .branch && $0.branchTarget == function.startAddress && $0.callee != nil
        }) else { return function }
        return function.replacingInstructionPayload(function.instructions.map { insn in
            guard insn.controlFlow == .branch, insn.branchTarget == function.startAddress, insn.callee != nil
            else { return insn }
            return Instruction(
                address: insn.address, text: insn.text, annotation: insn.annotation,
                controlFlow: insn.controlFlow, branchTarget: insn.branchTarget,
                callArguments: insn.callArguments, callSelf: insn.callSelf,
                resultConsumed: insn.resultConsumed, sourceType: insn.sourceType,
                detail: insn.detail, callee: .kept(nil), facts: insn.facts
            )
        })
    }

    private func annotateCallTargets(
        in function: DisassembledFunction,
        resolver: ReferenceResolver
    ) -> DisassembledFunction {
        let branchFlows: Set<ControlFlow> = [.call, .branch, .conditionalBranch]
        let instructions = function.instructions.map { insn -> Instruction in
            // objdump names a folded target after one of its symbols, in the
            // text and the annotation it demangled from it. The address takes
            // its heading's name on both front-ends.
            if let flow = insn.controlFlow, branchFlows.contains(flow),
               let target = insn.branchTarget, let name = resolver.declinedFoldName(at: target) {
                var text = insn.text
                for symbol in resolver.foldedCandidates[target] ?? [] {
                    text = text.replacingOccurrences(of: symbol, with: "0x\(String(target, radix: 16))")
                }
                return Instruction(
                    address: insn.address, text: text, annotation: "→ \(name)",
                    controlFlow: insn.controlFlow, branchTarget: insn.branchTarget,
                    callArguments: insn.callArguments, detail: insn.detail,
                    callee: .kept(name)
                )
            }
            // objdump numbers a stub section by its header's stub size, which
            // Go's linker writes as 6 for 12-byte stubs, so its `symbol stub
            // for:` named `clock_gettime`'s stub `_fcntl`. The stub table
            // reads the stride from the stubs (`stubStride`); where the two
            // disagree on a C import, the table's name stands, in the text
            // too, so no later parse of it reads objdump's.
            if let flow = insn.controlFlow, branchFlows.contains(flow), let target = insn.branchTarget,
               let range = insn.text.range(of: "symbol stub for: "),
               let name = resolver.callTargetName(at: target) {
                let raw = String(insn.text[range.upperBound...].prefix { !$0.isWhitespace && $0 != ";" })
                let bare = raw.hasPrefix("_") ? String(raw.dropFirst()) : raw
                if !Self.isSwiftMangled(raw), !name.isEmpty, bare != name {
                    return Instruction(
                        address: insn.address, text: insn.text.replacingOccurrences(of: raw, with: "_" + name),
                        annotation: insn.annotation, controlFlow: insn.controlFlow, branchTarget: insn.branchTarget,
                        callArguments: insn.callArguments, detail: insn.detail, callee: .kept(name)
                    )
                }
            }
            // Only name calls not already annotated — objdump's file-mode calls
            // carry their name in-text; this fills the bare-address in-process path.
            guard insn.annotation == nil,
                  let flow = insn.controlFlow, branchFlows.contains(flow),
                  let target = insn.branchTarget,
                  let name = resolver.callTargetName(at: target)
            else { return insn }
            let annotation = "→ \(name)"
            // The fact is the name this pass resolved, shared rather than
            // copied, whenever the annotation reads back as it.
            let parsed = DisassembledFunction.parsedCalleeName(text: insn.text, annotation: annotation)
            return Instruction(
                address: insn.address, text: insn.text, annotation: annotation,
                controlFlow: insn.controlFlow, branchTarget: insn.branchTarget,
                callArguments: insn.callArguments, detail: insn.detail,
                callee: .kept(parsed == name ? name : parsed)
            )
        }
        let qualified = instructions.map { insn -> Instruction in
            guard let flow = insn.controlFlow, branchFlows.contains(flow),
                  let callee = DisassembledFunction.calleeName(of: insn) else { return insn }
            var facts = insn.facts
            facts.arcIdentityContract = insn.branchTarget.map {
                resolver.arcIdentityContract(at: $0, named: callee)
            } ?? false
            facts.bodyPreservesSwiftError = insn.branchTarget.map(resolver.bodyPreservesSwiftError(at:)) ?? false
            facts.bodyProjectsBoxedExistential = insn.branchTarget.map(resolver.bodyProjectsBoxedExistential(at:)) ?? false
            facts.namedABIContract = insn.branchTarget.map {
                resolver.namedABIContract(at: $0, named: callee)
            } ?? false
            facts.nonThrowingABIContract = ValueTracer.hasKnownNonThrowingABIName(callee) && facts.namedABIContract
            facts.neverReturns = facts.namedABIContract && SwiftRuntimeSignatures.neverReturns.contains(callee)
            return Instruction(address: insn.address, text: insn.text, annotation: insn.annotation,
                               controlFlow: insn.controlFlow, branchTarget: insn.branchTarget,
                               callArguments: insn.callArguments, callSelf: insn.callSelf,
                               resultConsumed: insn.resultConsumed, sourceType: insn.sourceType,
                               detail: insn.detail, calleeDisplayName: insn.calleeDisplayName,
                               callee: .kept(insn.callee), facts: facts)
        }
        // A span with no instruction (a Go data span) is no body to share.
        let suspect = function.source == .foldedSymbols || function.instructions.isEmpty
            || resolver.declinedFoldName(at: function.startAddress) == nil
            ? nil : resolver.foldedCandidates[function.startAddress]
        if let suspect { return function.replacingInstructions(qualified, foldedCandidates: suspect) }
        return function.replacingInstructionPayload(qualified)
    }

    /// Resolve register-indirect calls only when value tracking proves the
    /// register came from a concrete address or pointer slot and that target is
    /// a known function. This covers concrete vtable/witness-table dispatch and
    /// GOT-loaded function pointers while leaving genuinely dynamic generic or
    /// block dispatch unresolved.
    private func annotateIndirectControlFlowTargets(
        in function: DisassembledFunction,
        targets: [UInt64: AbstractValue],
        resolver: ReferenceResolver,
        selfTypeName: String? = nil,
        vtableIndex: VTableIndex = VTableIndex(),
        callArguments: [UInt64: [AbstractValue]] = [:],
        selfFieldClass: (Int) -> String? = { _ in nil },
        argumentClass: (Int) -> String? = { _ in nil },
        argumentFieldClass: (Int, Int) -> String? = { _, _ in nil },
        argumentType: (Int) -> String? = { _ in nil }
    ) -> (function: DisassembledFunction, changesCFG: Bool) {
        /// Resolve a `blr` target to a (name, address). A class vtable dispatch is
        /// resolved through the class's metadata layout; anything else through the
        /// generic indirect-target resolver.
        // A generic function's protocol requirements, read once, only when a
        // call goes through one of its witness tables.
        let genericRequirements = targets.values.contains(where: {
            if case .loadedFrom(.genericWitnessTable, _) = $0 { true } else { false }
        }) ? Self.genericProtocolRequirements(of: function) : nil
        func resolve(_ value: AbstractValue, site: UInt64) -> (address: UInt64?, name: String, isSelfDispatch: Bool)? {
            if case .selfVTableMethod(let offset) = value,
               let selfTypeName,
               let address = vtableIndex.methodAddress(type: selfTypeName, offset: offset),
               let name = resolver.name(at: address, ownedBy: selfTypeName) {
                return (address, Self.namingItsProperty(name, ownedBy: selfTypeName), true)
            }
            if let dispatch = fieldVTableMethod(value) { return (dispatch.address, dispatch.name, false) }
            if let witness = existentialWitnessCall(value, site: site) { return (nil, witness, false) }
            if let witness = valueWitnessCall(value, site: site) { return (nil, witness, false) }
            if let witness = protocolWitnessCall(value, site: site) { return (nil, witness.name, false) }
            return resolver.indirectCallTarget(for: value).map { ($0.address, $0.name, false) }
        }
        /// A class method called on an object held in a stored field of
        /// `self`: `ldr x20, [x20, #k]; ldr x8, [x20]; ldr x8, [x8, #slot];
        /// blr x8`. The object is an instance of the field's declared class
        /// or a subclass, and a subclass keeps the slot for the method it
        /// overrides, so the slot names the declared class's method there.
        /// Only a slot the class's own vtable lists, and only when that
        /// implementation's demangled owner is the field's declared type:
        /// `VTableIndex` is keyed by simple name, and another module's class
        /// of the same name must not match.
        /// A call through word `k` of an opaque existential argument's
        /// witness table: `ldp x19, x21, [x0, #0x18]` (its metadata and
        /// table), `ldr x8, [x21, #k]`, the projected value in x20, and the
        /// metadata and table passed last. The parameter's printed type must
        /// be a protocol this image declares with an opaque existential, and
        /// the call must hand on that same metadata and table, as a witness
        /// takes them. Named `<requirement> witness for argN` from the
        /// protocol's descriptor.
        func existentialWitnessCall(_ value: AbstractValue, site: UInt64) -> String? {
            if let name = classBoundExistentialWitnessCall(value, site: site) { return name }
            guard case .loadedFrom(.loadedFrom(.argument(let argument), offset: 0x20), let offset) = value,
                  offset >= 8, offset % 8 == 0,
                  let type = argumentType(argument),
                  let descriptor = resolver.opaqueExistentialDescriptor(named: type),
                  let arguments = callArguments[site], arguments.count >= 2,
                  arguments[arguments.count - 1] == .loadedFrom(.argument(argument), offset: 0x20),
                  arguments[arguments.count - 2] == .loadedFrom(.argument(argument), offset: 0x18)
            else { return nil }
            if let requirement = resolver.protocolRequirement(descriptor: descriptor, word: offset / 8) {
                return "\(requirement.name) witness for arg\(argument)"
            }
            if let shape = resolver.protocolRequirementShape(descriptor: descriptor, word: offset / 8) {
                return "\(shape.protocolName) requirement \(shape.index) (\(shape.kind)) witness for arg\(argument)"
            }
            return nil
        }
        /// A call through word `k` of a class-bound existential argument's
        /// witness table (`any Named`, the object in xN and the table in
        /// xN+1): the call must pass `swift_getObjectType(object)` and that
        /// table last, as a witness on a class-bound existential takes them.
        func classBoundExistentialWitnessCall(_ value: AbstractValue, site: UInt64) -> String? {
            guard case .loadedFrom(.existentialWitnessTable(let argument), let offset) = value,
                  offset >= 8, offset % 8 == 0,
                  let type = argumentType(argument),
                  let descriptor = resolver.classBoundExistentialDescriptor(named: type),
                  let arguments = callArguments[site], arguments.count >= 2,
                  arguments[arguments.count - 1] == .existentialWitnessTable(argument: argument),
                  case .callResult(let typeSite) = arguments[arguments.count - 2],
                  let typeCall = function.instructions.first(where: { $0.address == typeSite }),
                  DisassembledFunction.calleeName(of: typeCall) == "swift_getObjectType",
                  callArguments[typeSite]?.first == .argument(argument)
            else { return nil }
            if let requirement = resolver.protocolRequirement(descriptor: descriptor, word: offset / 8) {
                return "\(requirement.name) witness for arg\(argument)"
            }
            if let shape = resolver.protocolRequirementShape(descriptor: descriptor, word: offset / 8) {
                return "\(shape.protocolName) requirement \(shape.index) (\(shape.kind)) witness for arg\(argument)"
            }
            return nil
        }
        /// A call's result has its callee's declared result type: x0 of a
        /// call whose demangled signature returns a plain class (or an
        /// Optional of one, which the dispatch only reaches non-nil). Not a
        /// specialization, whose printed signature can be its original's, and
        /// not an async callee, whose result is not x0 at the call.
        func callResultClass(_ site: UInt64) -> String? {
            guard let call = function.instructions.first(where: { $0.address == site }),
                  call.controlFlow == .call,
                  let name = DisassembledFunction.calleeName(of: call),
                  !name.contains("specialization"),
                  let signature = DisassembledFunction.splitSignature(name), !signature.isAsync
            else { return nil }
            return Self.plainNominalName(signature.result)
        }
        /// A class parameter of a free function is the same: its declared
        /// type, exactly as the signature prints it (`classArguments`).
        func fieldVTableMethod(_ value: AbstractValue) -> (address: UInt64, name: String)? {
            let receiverClass: String?, slot: Int
            switch value {
            case .loadedFrom(.loadedFrom(.selfFieldValue(let field), offset: 0), offset: let offset):
                receiverClass = selfFieldClass(field); slot = offset
            case .loadedFrom(.loadedFrom(.argument(let argument), offset: 0), offset: let offset):
                receiverClass = argumentClass(argument); slot = offset
            case .loadedFrom(.loadedFrom(.argumentField(let argument, let field), offset: 0), offset: let offset):
                receiverClass = argumentFieldClass(argument, field); slot = offset
            case .loadedFrom(.loadedFrom(.callResult(let site), offset: 0), offset: let offset):
                receiverClass = callResultClass(site); slot = offset
            default:
                return nil
            }
            guard slot >= 0, slot % 8 == 0,
                  let owner = receiverClass,
                  let simple = owner.split(separator: ".").last.map(String.init),
                  let address = vtableIndex.methodAddress(type: simple, offset: slot),
                  let name = resolver.name(at: address, ownedBy: simple),
                  name.hasPrefix(owner + ".")
            else { return nil }
            return (address, name)
        }
        /// A call through word `k` of a witness table that is one of the key
        /// arguments in `self`'s class metadata: `ldr x22, [x20]; ldr x1,
        /// [x22, #0x58]; ldr x8, [x1, #8]; blr x8` in a method of `Gauge<M:
        /// Meter>` calls Meter's requirement 0 on M. Named `<requirement>
        /// witness for <parameter>`, with the requirement's signature for
        /// laying out the call, only when the table's protocol and the
        /// slot's requirement are both proven.
        func protocolWitnessCall(_ value: AbstractValue, site: UInt64) -> (name: String, signature: String?)? {
            if case .loadedFrom(.genericWitnessTable(let index), let offset) = value {
                return genericWitnessCall(table: index, offset: offset).map { ($0.name, $0.signature) }
            }
            // A table `swift_conformsToProtocol(T, protocol descriptor)`
            // returned (include/swift/Runtime/Metadata.h): word k is the
            // protocol's requirement k - 1. A witness takes Self's metadata
            // and Self's table as its last two arguments
            // (lib/IRGen/GenProto.cpp, expandTrailingWitnessSignature), so
            // the call is one only when it passes this table last and T
            // just before it. Named by the requirement's method descriptor
            // where the image keeps it, else by the protocol and the
            // requirement's index and kind, which the descriptor holds.
            if case .loadedFrom(.callResult(let tableSite), let offset) = value, offset >= 8, offset % 8 == 0,
               let tableCall = function.instructions.first(where: { $0.address == tableSite }),
               DisassembledFunction.calleeName(of: tableCall)?.hasPrefix("swift_conformsToProtocol") == true,
               let lookup = callArguments[tableSite], lookup.count >= 2, case .address(let descriptor) = lookup[1],
               lookup[0] != .unknown,
               let arguments = callArguments[site], arguments.count >= 2,
               arguments[arguments.count - 1] == .callResult(tableSite), arguments[arguments.count - 2] == lookup[0] {
                let subject = conformingTypeSpelling(lookup[0])
                if let requirement = resolver.protocolRequirement(descriptor: descriptor, word: offset / 8) {
                    return ("\(requirement.name) witness for \(subject)", requirement.signature)
                }
                if let shape = resolver.protocolRequirementShape(descriptor: descriptor, word: offset / 8) {
                    return ("\(shape.protocolName) requirement \(shape.index) (\(shape.kind)) witness for \(subject)", nil)
                }
                return nil
            }
            guard case .loadedFrom(.selfVTableMethod(let tableOffset), let offset) = value,
                  offset >= 8, offset % 8 == 0, let selfTypeName,
                  let table = vtableIndex.witnessTable(type: selfTypeName, offset: tableOffset),
                  let requirement = resolver.protocolRequirement(descriptor: table.protocolDescriptor, word: offset / 8)
            else { return nil }
            return ("\(requirement.name) witness for \(table.parameter)", requirement.signature)
        }
        /// A call through word `k` of the witness table a generic function
        /// received for its protocol requirement `table`: `feed<A where A:
        /// M.Sink>(A, Int)` takes A's Sink table in x3, and `ldr x8, [x3,
        /// #8]; blr x8` calls Sink's requirement 0 on A. Its register assumed
        /// a table for every protocol requirement before it
        /// (`genericWitnessTableRegisters`); each of those, and this one, must
        /// be a protocol with a descriptor in this image, which only a Swift
        /// protocol that needs a table has (an `@objc` or marker protocol has
        /// none). The table must be for a parameter, not a member type.
        func genericWitnessCall(table: Int, offset: Int) -> (name: String, signature: String?)? {
            guard offset >= 8, offset % 8 == 0,
                  let requirements = genericRequirements?.requirements, table < requirements.count,
                  let subject = requirements[table].subject
            else { return nil }
            var descriptor: UInt64?
            for index in 0 ... table {
                guard let address = resolver.protocolDescriptor(named: requirements[index].protocolName) else { return nil }
                descriptor = address
            }
            guard let descriptor else { return nil }
            if let requirement = resolver.protocolRequirement(descriptor: descriptor, word: offset / 8) {
                return ("\(requirement.name) witness for \(subject)", requirement.signature)
            }
            // An image built without library evolution keeps no method
            // descriptor symbols, so the requirement has no name there. The
            // protocol descriptor still gives its index and kind, as for a
            // table `swift_conformsToProtocol` returned.
            guard let shape = resolver.protocolRequirementShape(descriptor: descriptor, word: offset / 8)
            else { return nil }
            return ("\(shape.protocolName) requirement \(shape.index) (\(shape.kind)) witness for \(subject)", nil)
        }
        /// A call through slot `k` of the value-witness table of the
        /// metadata a type metadata accessor returned: `[[metadata - 8] +
        /// k]` (swift/include/swift/ABI/Metadata.h puts the table pointer
        /// just before the metadata; ValueWitness.def orders the slots).
        /// Only the eight function slots every table has; past them come
        /// the size, stride and flags.
        /// The name a descriptor argument has: a GOT slot the loader binds
        /// (`associated type descriptor for Swift.Sequence.Element`) or a
        /// symbol in this image. Nil when nothing names it.
        func descriptorName(_ value: AbstractValue) -> String? {
            switch value {
            case .loaded(let slot): return resolver.loadedName(at: slot)
            case .address(let address): return resolver.callTargetName(at: address)
            default: return nil
            }
        }
        /// A conforming type's metadata as a witness name spells it: a
        /// generic parameter, an argument, an accessor's type, else `?`.
        func conformingTypeSpelling(_ value: AbstractValue) -> String {
            switch value {
            case .genericMetadata(let name): return name
            case .argument(let index): return "arg\(index)"
            case .callResult(let site):
                let prefix = "type metadata accessor for "
                if let call = function.instructions.first(where: { $0.address == site }),
                   let callee = DisassembledFunction.calleeName(of: call), callee.hasPrefix(prefix), callee.count > prefix.count {
                    return String(callee.dropFirst(prefix.count))
                }
                return "?"
            default: return "?"
            }
        }
        func valueWitnessCall(_ value: AbstractValue, site: UInt64) -> String? {
            let callSite = site
            /// Whether `metadata` is proven an enum's: a slot the loader
            /// binds to an enum's metadata symbol, or the result of a direct
            /// call to an enum's metadata accessor. A generic parameter, an
            /// incoming argument, an associated type and a type a mangled
            /// name spells carry no nominal kind here, so none is an enum.
            func isEnumMetadata(_ metadata: AbstractValue) -> Bool {
                switch metadata {
                case .loaded(let slot):
                    return resolver.bindsEnumMetadata(at: slot)
                case .callResult(let site):
                    guard let call = function.instructions.first(where: { $0.address == site }),
                          call.controlFlow == .call, let target = call.branchTarget
                    else { return false }
                    return resolver.returnsEnumMetadata(accessorAt: target)
                default:
                    return false
                }
            }
            /// The witness at `offset` in a value-witness table: one of the
            /// eight every table has, or an enum's three after its size,
            /// stride, flags and extra inhabitant count (`+0x58`, ValueWitness.def).
            /// An enum slot exists only in an enum's table
            /// (`EnumValueWitnessTable`, swift/include/swift/ABI/Metadata.h):
            /// any other table ends at +0x58 and the word there is another
            /// object's. So it is named only when the call passes the
            /// metadata it was loaded through where the witness takes its
            /// metadata, its last parameter, and that metadata is proven an
            /// enum's. Passing the metadata back proves which type the call
            /// is for, never that the type is an enum.
            func slotName(_ offset: Int, metadata: AbstractValue) -> String? {
                guard offset >= 0, offset % 8 == 0 else { return nil }
                if offset / 8 < MetadataSymbolizer.valueWitnessNames.count {
                    return MetadataSymbolizer.valueWitnessNames[offset / 8]
                }
                guard offset >= 0x58, (offset - 0x58) / 8 < MetadataSymbolizer.enumValueWitnessNames.count else { return nil }
                let name = MetadataSymbolizer.enumValueWitnessNames[(offset - 0x58) / 8]
                guard let arity = DisassembledFunction.valueWitnessArity[name],
                      let arguments = callArguments[callSite], arguments.count >= arity, arguments[arity - 1] == metadata,
                      isEnumMetadata(metadata)
                else { return nil }
                return name
            }
            // Metadata loaded from a slot the loader fixes (a GOT or literal
            // pool entry bound to `type metadata for X`): `ldr x2, [x2,
            // #0x60]; ldur x8, [x2, #-0x8]; ldr x8, [x8, #k]; blr x8`.
            if case .loadedFrom(.loadedThrough(let slot, offset: -8), let offset) = value,
               let witness = slotName(offset, metadata: .loaded(slot)),
               // `loadedName` names only a slot the loader owns.
               let name = resolver.loadedName(at: slot), name.hasPrefix("type metadata for "),
               name.count > "type metadata for ".count {
                return "\(witness) value witness for \(name.dropFirst("type metadata for ".count))"
            }
            guard case .loadedFrom(.loadedFrom(let metadata, offset: -8), let offset) = value,
                  let slot = slotName(offset, metadata: metadata)
            else { return nil }
            // A generic parameter's metadata, as the function received it.
            if case .genericMetadata(let name) = metadata { return "\(slot) value witness for \(name)" }
            // An argument no signature types: a stripped generic function's
            // metadata is only an incoming register. `[[arg - 8] + k]` is a
            // value witness when the call passes that same argument where
            // the witness takes its metadata, its last parameter
            // (swift/include/swift/ABI/ValueWitness.def): `destroy(x, T)`,
            // `initializeWithCopy(dest, src, T)`. Named for the argument, as
            // it renders: no type is known.
            if case .argument(let index) = metadata {
                guard let arity = DisassembledFunction.valueWitnessArity[slot],
                      let arguments = callArguments[site], arguments.count >= arity,
                      arguments[arity - 1] == metadata
                else { return nil }
                return "\(slot) value witness for arg\(index)"
            }
            // The metadata in word 3 of the existential container an
            // argument points to (`ldr x2, [x0, #0x18]; ldur x8, [x2, #-8];
            // ldr x8, [x8]` in `outlined init with copy of M.Shape`), under
            // the same proof: the call passes it where the witness takes its
            // metadata. Named for where it was read, as no type is known.
            if case .loadedFrom(.argument(let index), offset: 0x18) = metadata {
                guard let arity = DisassembledFunction.valueWitnessArity[slot],
                      let arguments = callArguments[site], arguments.count >= arity,
                      arguments[arity - 1] == metadata
                else { return nil }
                return "\(slot) value witness for the metadata at arg\(index) + 0x18"
            }
            // A generic argument of `self`'s class, read from its isa:
            // `ldr x12, [x20]; ldr x23, [x12, #0x50]` in a method of
            // `LRUCache<A, B>`.
            if case .selfVTableMethod(let argument) = metadata, let selfTypeName,
               let parameter = vtableIndex.genericParameter(type: selfTypeName, offset: argument) {
                return "\(slot) value witness for \(parameter)"
            }
            guard case .callResult(let site) = metadata,
                  let call = function.instructions.first(where: { $0.address == site }),
                  let callee = DisassembledFunction.calleeName(of: call)
            else { return nil }
            let prefix = "type metadata accessor for "
            if callee.hasPrefix(prefix), callee.count > prefix.count {
                return "\(slot) value witness for \(callee.dropFirst(prefix.count))"
            }
            // An associated type's metadata: `swift_getAssociatedTypeWitness(
            // request, table, T, requirements base, associated type
            // descriptor)` returns T's witness for the associated type the
            // descriptor names (include/swift/Runtime/Metadata.h). Named
            // `<slot> value witness for T.Element` when the descriptor is
            // named and the call passes this metadata back as its last
            // argument; T is spelled as it renders, `?` when unknown.
            if callee == "swift_getAssociatedTypeWitness", let arguments = callArguments[site], arguments.count >= 5,
               let descriptor = descriptorName(arguments[4]),
               descriptor.hasPrefix("associated type descriptor for "),
               let associated = descriptor.split(separator: ".").last, !associated.contains(" "),
               let arity = DisassembledFunction.valueWitnessArity[slot],
               let witnessArguments = callArguments[callSite], witnessArguments.count >= arity,
               witnessArguments[arity - 1] == metadata {
                return "\(slot) value witness for \(conformingTypeSpelling(arguments[2])).\(associated)"
            }
            // The mangled-name metadata helpers fetch the type their cache
            // variable (V1) or name pair (V2) spells.
            let arguments = callArguments[site] ?? []
            if callee == "__swift_instantiateConcreteTypeFromMangledName", case .address(let cache)? = arguments.first,
               let type = MangledNamePair.typeName(atCacheVariable: cache, in: resolver.machO, fixups: resolver.chainedFixups) {
                return "\(slot) value witness for \(type)"
            }
            if callee == Self.mangledNameMetadataHelperName, arguments.count >= 2, case .address(let pair) = arguments[1],
               let type = MangledNamePair.typeName(at: pair, in: resolver.machO, fixups: resolver.chainedFixups) {
                return "\(slot) value witness for \(type)"
            }
            return nil
        }
        let ownAddresses = Set(function.instructions.map(\.address))
        var changesCFG = false
        let instructions = function.instructions.map { insn -> Instruction in
            guard insn.branchTarget == nil,
                  insn.controlFlow == .call || insn.controlFlow == .branch,
                  let value = targets[insn.address],
                  let resolved = resolve(value, site: insn.address)
            else { return insn }
            let named = resolved.name + (resolved.isSelfDispatch ? DisassembledFunction.selfDispatchMarker : "")
            let annotation = insn.annotation.map { "\($0)  → \(named)" } ?? "→ \(named)"
            let parsed = DisassembledFunction.parsedCalleeName(text: insn.text, annotation: annotation)
            // A `br` resolved to an address inside this function is a tail
            // call that happens to land here (`return countdown(n - 1)`
            // through self's vtable, which an override may own), not a jump:
            // as a branch target it became an edge, and the call a loop.
            let target = insn.controlFlow == .branch && resolved.address.map(ownAddresses.contains) == true
                ? nil : resolved.address
            if insn.controlFlow == .branch, target != insn.branchTarget { changesCFG = true }
            var facts = insn.facts
            facts.isSelfDispatch = resolved.isSelfDispatch
            facts.arcIdentityContract = resolver.arcIdentityContract(for: value, named: resolved.name)
            facts.namedABIContract = resolver.namedABIContract(for: value, named: resolved.name)
            facts.nonThrowingABIContract = ValueTracer.hasKnownNonThrowingABIName(resolved.name) && facts.namedABIContract
            facts.neverReturns = facts.namedABIContract && SwiftRuntimeSignatures.neverReturns.contains(resolved.name)
            // A call that never returns ends its block: the edge to what
            // follows it goes.
            if facts.neverReturns { changesCFG = true }
            facts.bodyPreservesSwiftError = resolver.bodyPreservesSwiftError(for: value)
            facts.bodyProjectsBoxedExistential = resolver.bodyProjectsBoxedExistential(for: value)
            let protocolWitness = protocolWitnessCall(value, site: insn.address)
            if let witness = protocolWitness, witness.name == resolved.name, let signature = witness.signature {
                facts.witnessRequirement = signature
            }
            facts.isWitnessDispatch = resolved.address == nil
                && (protocolWitness?.name == resolved.name || valueWitnessCall(value, site: insn.address) == resolved.name)
            return Instruction(
                address: insn.address, text: insn.text, annotation: annotation,
                controlFlow: insn.controlFlow, branchTarget: target,
                callArguments: insn.callArguments, callSelf: insn.callSelf,
                resultConsumed: insn.resultConsumed, sourceType: insn.sourceType,
                detail: insn.detail, callee: .kept(parsed == named ? named : parsed), facts: facts
            )
        }
        return (function.replacingInstructions(instructions), changesCFG)
    }

    /// VM range of a named section, if present.
    private func sectionRange(named name: String, in machO: MachOFile) -> Range<UInt64>? {
        guard let section = machO.sections.first(where: { $0.sectionName == name && $0.size > 0 })
        else { return nil }
        let start = UInt64(section.address)
        return start ..< (start + UInt64(section.size))
    }

    /// VM address ranges of C-string-literal sections (`__cstring`,
    /// `__objc_methname`, …). Used to safely resolve string-pointer arguments.
    private func stringSectionRanges(in machO: MachOFile) -> [Range<UInt64>] {
        machO.sections.compactMap { section in
            guard section.flags.type == .cstring_literals, section.size > 0 else { return nil }
            let start = UInt64(section.address)
            return start ..< (start + UInt64(section.size))
        }
    }

    /// Resolves a target address to a display name: a known function/descriptor,
    /// a C-string literal (quoted, only inside cstring sections), or a demangled
    /// Swift mangled-name string. Never guesses at arbitrary data.
    struct ReferenceResolver {
        let names: [UInt64: String]
        let stringRanges: [Range<UInt64>]
        let machO: MachOFile
        let demangleSymbol: @Sendable (String) -> String?
        /// Selector names, by selref slot and by string address — the two ways a
        /// call site can name one.
        var selectors = SelectorTable()
        /// VM range of `__cfstring`, whose entries are the `@"…"` literals.
        var cfStringRange: Range<UInt64>?
        /// Cross-image export/stub resolver for dyld-cache pointer slots.
        var cacheSymbols: CacheSymbolResolver?
        /// Reads across dyld subcache files. A cache image's __AUTH_CONST — where
        /// its __cfstring lives — is usually in a *different* subcache than its
        /// header, so `machO.fileOffset(of:)` returns nil for those addresses and
        /// every read has to go through the full cache instead.
        var cacheReader: CacheReader?
        /// Import/export identity for ARC calls. Display names never supply it.
        var arcFunctions: [UInt64: RuntimeFunctionReference] = [:]
        /// Validated import identities for the no-Swift-error ABI proof.
        var nonThrowingABIFunctions: [UInt64: RuntimeFunctionReference] = [:]
        /// Exact entry addresses whose complete projection body was checked.
        var boxedExistentialProjectionBodies: Set<UInt64> = []
        private var swiftErrorPreservingBodies: Set<UInt64> = []

        func withSwiftErrorBodyProofs(_ facts: [UInt64: CalleeRegisterFacts]) -> Self {
            var resolver = self
            resolver.swiftErrorPreservingBodies = Set(facts.compactMap { $0.value.bodyPreservesSwiftError ? $0.key : nil })
            return resolver
        }

        func bodyProjectsBoxedExistential(at target: UInt64) -> Bool {
            boxedExistentialProjectionBodies.contains(target)
        }

        func bodyProjectsBoxedExistential(for value: AbstractValue) -> Bool {
            fixedFunctionTarget(for: value).map(bodyProjectsBoxedExistential(at:)) ?? false
        }

        func bodyPreservesSwiftError(at target: UInt64) -> Bool {
            swiftErrorPreservingBodies.contains(target)
        }

        func bodyPreservesSwiftError(for value: AbstractValue) -> Bool {
            fixedFunctionTarget(for: value).map(bodyPreservesSwiftError(at:)) ?? false
        }

        /// A target derived from immutable image data, never a mutable load.
        func fixedFunctionTarget(for value: AbstractValue) -> UInt64? {
            switch value {
            case .address(let target), .immediate(let target):
                return target
            case .loaded(let slot):
                guard holdsFixedPointer(at: slot), let target = pointerTarget(at: slot) else { return nil }
                return target
            case .loadedThrough(let slot, let offset):
                guard offset >= 0, holdsFixedPointer(at: slot), let object = pointerTarget(at: slot) else { return nil }
                let field = object &+ UInt64(offset)
                guard holdsFixedPointer(at: field), let target = pointerTarget(at: field) else { return nil }
                return target
            default: return nil
            }
        }
        /// File-backed byte ranges of a standalone image; nil inside a cache.
        var fileRanges: FileBackedRanges?
        /// Every name identical code folding put at an address (symbols or
        /// metadata candidates). `names` holds one of them; a consumer that knows
        /// which owner it reached the address through picks from these instead.
        var foldedCandidates: [UInt64: [String]] = [:]
        /// Every protocol witness table with a symbol: its extent (to the
        /// next symbol) and the conformance it is for.
        var witnessTables: [(range: Range<UInt64>, conformance: String)] = []
        /// Every protocol and method descriptor symbol, demangled, by address
        /// (`protocolRequirement(descriptor:word:)`).
        var protocolDescriptorSymbols: [UInt64: [String]] = [:]
        /// Loader-proven external entries, separate from presentation names.
        var importedStubFunctions: [UInt64: ImportedFunctionReference] = [:]
        /// The mangled symbol of each generic specialization in the image, by
        /// address, so a call to one can be laid out from its substituted
        /// signature (`specializedSignature`). An address the linker folded
        /// several symbols onto has none: the bodies of `bump<Int>` and
        /// `bump<UInt>` can be one, and the symbol there names either.
        var specializationSymbols: [UInt64: String] = [:]
        /// Fixed pointer positions proved by an unambiguous compiler-helper symbol.
        var compilerHelperGPInputPrefixes: [UInt64: Int] = [:]

        static func compilerHelperGPInputPrefixes(
            labels: [UInt64: String], names: [UInt64: String], folded: [UInt64: [String]]
        ) -> [UInt64: Int] {
            var prefixes: [UInt64: Int] = [:]
            for (address, symbol) in labels {
                guard (folded[address]?.count ?? 0) <= 1, let name = names[address],
                      let prefix = DisassembledFunction.compilerHelperGPInputPrefix(symbol: symbol, printedName: name)
                else { continue }
                prefixes[address] = prefix
            }
            return prefixes
        }

        /// The substituted signature of the specialization a call to `target`
        /// names, when its symbol proves one.
        func specializedSignature(at target: UInt64, printedName: String) -> String? {
            guard let symbol = specializationSymbols[target] else { return nil }
            return DisassembledFunction.specializedSignature(symbol: symbol, printedName: printedName)
        }

        /// Preserve this reason separately from an ordinary nil: a fallback
        /// must not reinterpret a declined SIL index as positional arguments.
        func specializedSignatureProof(at target: UInt64, printedName: String) -> SpecializedSignatureProof {
            guard printedName.hasPrefix("generic specialization <"), let symbol = specializationSymbols[target]
            else { return .unavailable }
            return DisassembledFunction.specializedSignatureProof(symbol: symbol, printedName: printedName)
        }

        /// What the symbol at `target` proves about the printed name. A
        /// folded target has no symbol, so nothing beyond the name.
        func specializationClause(at target: UInt64, printedName: String) -> SpecializationClause {
            guard let symbol = specializationSymbols[target] else { return .absent }
            return DisassembledFunction.specializationClause(symbol: symbol, printedName: printedName)
        }

        /// The requirement a witness table of the protocol whose descriptor
        /// is at `descriptor` holds in word `word`: its printed signature
        /// (`M.P.scaled(by: Swift.Int) -> Swift.Int`, as its method
        /// descriptor's symbol demangles) and its name with argument labels
        /// only (`M.P.scaled(by:)`). Word 0 is the conformance descriptor
        /// and requirement N is word N+1 (WitnessTableFirstRequirementOffset,
        /// swift/include/swift/ABI/MetadataValues.h).
        ///
        /// The descriptor (swift/include/swift/ABI/Metadata.h,
        /// TargetProtocolDescriptor) is a 24-byte header (flags, parent, name,
        /// NumRequirementsInSignature, NumRequirements, associated type
        /// names), then 12 bytes per requirement-signature entry, then 8
        /// bytes per requirement (flags, default implementation). Declined:
        /// a cache image or an unreadable descriptor; a descriptor not of a
        /// protocol, or of a special one (Error; a COM protocol carries an
        /// interface ID before its requirements); a requirement past the
        /// count, or not a synchronous method, initializer, getter or setter
        /// (a base protocol or associated type, a coroutine, an async
        /// function whose slot holds a function pointer record); and any
        /// requirement whose address has no `method descriptor for` symbol
        /// naming a member of the protocol the descriptor's own symbol names.
        /// The address of the in-image descriptor of the protocol printed
        /// `name`: the one address whose only descriptor symbol is
        /// `protocol descriptor for <name>`.
        func protocolDescriptor(named name: String) -> UInt64? {
            let symbol = "protocol descriptor for " + name
            let addresses = protocolDescriptorSymbols.filter { $0.value.contains(symbol) }
            guard addresses.count == 1, let match = addresses.first, match.value.count == 1 else { return nil }
            return match.key
        }

        /// The protocol a descriptor in this image describes, and the index
        /// and kind of the requirement at witness-table `word`, read from
        /// the descriptor itself: a stripped image keeps no method
        /// descriptor to name the requirement, but the descriptor names its
        /// protocol and module (relative pointers at +8 and +4,
        /// TargetProtocolDescriptor) and each requirement's kind. The same
        /// declines as `protocolRequirement`, and a protocol nested in
        /// anything but a module.
        func protocolRequirementShape(descriptor: UInt64, word: Int) -> (protocolName: String, index: Int, kind: String)? {
            guard machO.cache == nil, word >= 1,
                  let base = machO.fileOffset(of: descriptor).map(Int.init),
                  let flags = UnrecordedTypes.read(base, as: UInt32.self, in: machO),
                  let signatureCount = UnrecordedTypes.read(base + 12, as: UInt32.self, in: machO),
                  let requirementCount = UnrecordedTypes.read(base + 16, as: UInt32.self, in: machO),
                  flags & 0x1F == 3, (flags >> 18) & 0x3F == 0,
                  word - 1 < Int(requirementCount), signatureCount < 0x10000,
                  let requirementFlags = UnrecordedTypes.read(base + 24 + 12 * Int(signatureCount) + 8 * (word - 1), as: UInt32.self, in: machO),
                  requirementFlags & 0x20 == 0
            else { return nil }
            let kinds = [1: "method", 2: "init", 3: "getter", 4: "setter"]
            guard let kind = kinds[Int(requirementFlags & 0x0F)] else { return nil }
            // A name is a direct relative pointer to a C string, which can
            // start at an odd address. Only the parent field is indirectable:
            // its low bit means "through a GOT slot", which is declined.
            func relative(_ fieldOffset: Int, from address: UInt64, fileBase: Int, indirectable: Bool = false) -> UInt64? {
                guard let raw = UnrecordedTypes.read(fileBase + fieldOffset, as: Int32.self, in: machO),
                      !indirectable || raw & 1 == 0
                else { return nil }
                return UInt64(bitPattern: Int64(bitPattern: address &+ UInt64(fieldOffset)) &+ Int64(raw))
            }
            guard let nameAddress = relative(8, from: descriptor, fileBase: base),
                  let name = Self.cString(at: nameAddress, in: machO, ranges: fileRanges), !name.isEmpty,
                  let parent = relative(4, from: descriptor, fileBase: base, indirectable: true),
                  let parentBase = machO.fileOffset(of: parent).map(Int.init),
                  let parentFlags = UnrecordedTypes.read(parentBase, as: UInt32.self, in: machO), parentFlags & 0x1F == 0,
                  let moduleNameAddress = relative(8, from: parent, fileBase: parentBase),
                  let module = Self.cString(at: moduleNameAddress, in: machO, ranges: fileRanges), !module.isEmpty
            else { return nil }
            return ("\(module).\(name)", word - 1, kind + (requirementFlags & 0x10 == 0 ? ", static" : ""))
        }

        /// The descriptor of an in-image protocol named exactly `name` whose
        /// existential is opaque: not class-constrained (ProtocolContext
        /// flags bit 16 set: `ProtocolClassConstraint::Any`) and no special
        /// protocol (`Error`'s existential is a box). A value of such an
        /// `any P` is a five-word container, passed and held by address.
        /// The descriptor of an in-image Swift protocol named exactly `name`
        /// whose existential is class-bound (bit 16 clear:
        /// `ProtocolClassConstraint::Class`, no special protocol): the object
        /// and one witness table. An `@objc` protocol has no Swift descriptor,
        /// and its existential takes no table.
        func classBoundExistentialDescriptor(named name: String) -> UInt64? {
            guard machO.cache == nil, let descriptor = protocolDescriptor(named: name),
                  let base = machO.fileOffset(of: descriptor).map(Int.init),
                  let flags = UnrecordedTypes.read(base, as: UInt32.self, in: machO),
                  flags & 0x1F == 3, (flags >> 16) & 1 == 0, (flags >> 18) & 0x3F == 0
            else { return nil }
            return descriptor
        }

        func opaqueExistentialDescriptor(named name: String) -> UInt64? {
            guard machO.cache == nil, let descriptor = protocolDescriptor(named: name),
                  let base = machO.fileOffset(of: descriptor).map(Int.init),
                  let flags = UnrecordedTypes.read(base, as: UInt32.self, in: machO),
                  flags & 0x1F == 3, (flags >> 16) & 1 == 1, (flags >> 18) & 0x3F == 0
            else { return nil }
            return descriptor
        }

        func protocolRequirement(descriptor: UInt64, word: Int) -> (signature: String, name: String)? {
            guard machO.cache == nil, word >= 1,
                  let base = machO.fileOffset(of: descriptor).map(Int.init),
                  let flags = UnrecordedTypes.read(base, as: UInt32.self, in: machO),
                  let signatureCount = UnrecordedTypes.read(base + 12, as: UInt32.self, in: machO),
                  let requirementCount = UnrecordedTypes.read(base + 16, as: UInt32.self, in: machO),
                  // ContextDescriptorKind::Protocol is 3; SpecialProtocol
                  // is bits 2-7 of the kind-specific flags (bits 16-31).
                  flags & 0x1F == 3, (flags >> 18) & 0x3F == 0,
                  word - 1 < Int(requirementCount), signatureCount < 0x10000
            else { return nil }
            let offset = 24 + 12 * Int(signatureCount) + 8 * (word - 1)
            let address = descriptor + UInt64(offset)
            // ProtocolRequirementFlags: kind in bits 0-3 (Method 1, Init 2,
            // Getter 3, Setter 4), IsAsync 0x20.
            guard let requirementFlags = UnrecordedTypes.read(base + offset, as: UInt32.self, in: machO),
                  (1 ... 4).contains(requirementFlags & 0x0F), requirementFlags & 0x20 == 0,
                  let protocolSymbols = protocolDescriptorSymbols[descriptor], protocolSymbols.count == 1,
                  let requirementSymbols = protocolDescriptorSymbols[address], requirementSymbols.count == 1,
                  let protocolName = protocolSymbols.first, protocolName.hasPrefix("protocol descriptor for "),
                  let requirement = requirementSymbols.first, requirement.hasPrefix("method descriptor for ")
            else { return nil }
            let owner = protocolName.dropFirst("protocol descriptor for ".count) + "."
            var signature = String(requirement.dropFirst("method descriptor for ".count))
            let isStatic = signature.hasPrefix("static ")
            if isStatic { signature.removeFirst("static ".count) }
            guard owner.count > 1, signature.hasPrefix(owner),
                  let name = Self.requirementName(signature)
            else { return nil }
            return ((isStatic ? "static " : "") + signature, (isStatic ? "static " : "") + name)
        }

        /// A requirement's name with its argument labels and no types:
        /// `M.P.scaled(by: Swift.Int) -> Swift.Int` is `M.P.scaled(by:)`,
        /// `M.P.send<A where A1: Swift.Encodable>(A1) throws -> ()` is
        /// `M.P.send(_:)`, `M.P.label.getter : Swift.Int` is
        /// `M.P.label.getter`. Nil for anything else.
        static func requirementName(_ signature: String) -> String? {
            func isQualifiedIdentifier(_ text: Substring) -> Bool {
                !text.isEmpty && text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }
            }
            if let parts = DisassembledFunction.splitSignature(signature),
               let range = DisassembledFunction.outermostArgumentListRange(of: parts.head) {
                var name = parts.head[..<range.lowerBound].dropLast()
                if let open = name.firstIndex(of: "<"), name.hasSuffix(">") { name = name[..<open] }
                guard isQualifiedIdentifier(name) else { return nil }
                let labels = DisassembledFunction.splitTopLevelArguments(parts.head[range]).map { parameter -> String in
                    guard let colon = parameter.range(of: ": "),
                          isQualifiedIdentifier(parameter[..<colon.lowerBound]),
                          !parameter[..<colon.lowerBound].contains(".")
                    else { return "_:" }
                    return parameter[..<colon.lowerBound] + ":"
                }
                return name + "(" + labels.joined() + ")"
            }
            guard let colon = DisassembledFunction.topLevelRange(of: " : ", in: signature) else { return nil }
            let name = signature[..<colon.lowerBound]
            guard isQualifiedIdentifier(name), name.hasSuffix(".getter") || name.hasSuffix(".setter") else { return nil }
            return String(name)
        }

        static func specializationSymbols(
            labels: [UInt64: String], names: [UInt64: String], folded: [UInt64: [String]]
        ) -> [UInt64: String] {
            var symbols: [UInt64: String] = [:]
            for (address, name) in names where DisassembledFunction.isSpecializationName(name) {
                guard (folded[address]?.count ?? 0) <= 1, let symbol = labels[address] else { continue }
                symbols[address] = symbol
            }
            return symbols
        }

        /// The witness a conformance's table holds at `slot`, when `target`
        /// is folded: the table's symbol names the conformance, and the one
        /// candidate that is that conformance's witness is the function the
        /// slot was filled with. Nil when the slot is in no table, or no
        /// candidate (or more than one) is that conformance's witness.
        func witnessName(at target: UInt64, loadedFrom slot: UInt64) -> String? {
            // Two tables at one address (aliased symbols) disagree: decline.
            let conformances = Set(witnessTables.filter { $0.range.contains(slot) }.map(\.conformance))
            guard declinedFoldName(at: target) != nil, conformances.count == 1, let conformance = conformances.first
            else { return nil }
            let suffix = " in conformance \(conformance)"
            let witnesses = Set((foldedCandidates[target] ?? []).compactMap { demangleSymbol($0) }
                .filter { $0.hasPrefix("protocol witness for ") && $0.hasSuffix(suffix) })
            return witnesses.count == 1 ? witnesses.first : nil
        }

        /// The heading's name, `sub_<addr>`, when `names` declines to pick
        /// one of the symbols folded onto `address`; nil anywhere else.
        func declinedFoldName(at address: UInt64) -> String? {
            guard foldedCandidates[address] != nil, let name = names[address],
                  name == "sub_\(String(address, radix: 16))"
            else { return nil }
            return name
        }

        /// The candidate at `address` that belongs to `typeName` (its simple
        /// name is a component of the member's qualified context), or nil. At a
        /// folded address `names` holds `sub_<addr>`, and the owner picks among
        /// the folded symbols only when it proves one: two of `typeName`'s own
        /// members folded together leave the slot's member unknown.
        func name(at address: UInt64, ownedBy typeName: String) -> String? {
            let candidates = (foldedCandidates[address] ?? []).map { demangleSymbol($0) ?? $0 }
                + [name(at: address)].compactMap { $0 }
            let members = Set(candidates.filter { Self.isMember($0, of: typeName) })
            return members.count == 1 ? members.first : nil
        }

        static func isMember(_ name: String, of typeName: String) -> Bool {
            // A class method is a member too: its name leads with `static `,
            // which read as the whole qualified name.
            let member = name.hasPrefix("static ") ? name.dropFirst("static ".count) : Substring(name)
            let qualified = member.prefix { $0 != "(" && $0 != " " }
            return qualified.split(separator: ".").dropLast().contains { $0 == typeName }
        }

        /// The selector a loaded address denotes, when that address is a selref
        /// slot. Nil for every other load.
        func selector(at slot: UInt64) -> String? { selectors.bySelref[slot] }

        /// A display name for the *contents* of `slot` — what an `ldr` from it
        /// yields. Either a selector ref, or a GOT-style slot bound to an
        /// imported symbol (`_OBJC_CLASS_$_NSUserDefaults` → `NSUserDefaults`,
        /// which is how a class-method receiver is materialised). Nil for any
        /// other load: unnamed data we must not guess at.
        func loadedName(at slot: UInt64) -> String? {
            if let selector = selectors.bySelref[slot] { return "@selector(\(selector))" }
            // A bind in a slot the program can rewrite names only the value
            // it starts with: `int (*hook)(const char *) = puts;` in
            // __DATA,__data rendered `keep(puts)` after `silence` could have
            // replaced it.
            guard holdsLoaderOwnedPointer(at: slot), let symbol = boundSymbol(at: slot) else { return nil }
            if symbol.hasPrefix(Self.classSymbolPrefix) {
                return String(symbol.dropFirst(Self.classSymbolPrefix.count))
            }
            if let demangled = demangleSymbol(symbol) { return demangled }
            return symbol.hasPrefix("_") ? String(symbol.dropFirst()) : symbol
        }

        /// Super2 starts above the current class, so its search reference
        /// must name that exact class, without using presentation names.
        func objCSuperReferenceSlots(to ownerAddress: UInt64) -> Set<UInt64> {
            guard let fileRanges else { return [] }
            var slots = Set<UInt64>()
            for section in machO.sections where section.sectionName == "__objc_superrefs" {
                let start = UInt64(section.address)
                let (end, overflow) = start.addingReportingOverflow(UInt64(section.size))
                guard !overflow, let size = Int(exactly: section.size), size >= 8,
                      size.isMultiple(of: 8), fileRanges.holdsBytes(at: start, count: size)
                else { continue }
                for slot in stride(from: start, to: end, by: 8) {
                    if pointerTarget(at: slot) == ownerAddress {
                        slots.insert(slot)
                    }
                }
            }
            return slots
        }

        /// Validate the Darwin arm64 selector island: load the actual selref
        /// into x1 and the fixed import into x16 before branching through it.
        /// Clang's nullary method declaration has no variadic parameters.
        func isProvenNullaryObjCStub(at address: UInt64, engine: CapstoneEngine) -> Bool {
            let bytes = 20
            guard machO.sections.contains(where: { section in
                let start = UInt64(section.address)
                return section.sectionName == "__objc_stubs" && section.size >= bytes
                    && address >= start && address - start <= UInt64(section.size - bytes)
            }), let file = fileRanges?.fileBytes(at: address), file.available >= bytes,
               let code: [UInt8] = try? machO.readElements(offset: file.offset, numberOfElements: bytes)
            else { return false }
            let instructions = engine.disassemble(Data(code), address: address)
            guard instructions.count == 5, let branch = instructions[4].detail,
                  branch.id == AARCH64_INS_BR, branch.operands.count == 1,
                  branch.operands.first?.operand.register?.key == "x16"
            else { return false }
            for (first, register) in [(0, "x1"), (2, "x16")] {
                guard let adrp = instructions[first].detail, adrp.id == AARCH64_INS_ADRP,
                      adrp.operands.first?.operand.register?.key == register,
                      let load = instructions[first + 1].detail, load.id == AARCH64_INS_LDR,
                      load.operands.count == 2, !load.writeback, !load.postIndex,
                      load.operands.first?.operand.register?.key == register,
                      load.operands.first?.operand.register?.widthBits == 64,
                      case .memory(let base?, nil, _) = load.operands[1].operand, base.key == register
                else { return false }
            }
            let state = ValueTracer().finalState(of: instructions.prefix(4).map {
                Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow, detail: $0.detail)
            })
            guard case .loaded(let slot)? = state["x1"], let selector = selectors.bySelref[slot],
                  !selector.contains(":"), let target = state["x16"]
            else { return false }
            return namedABIContract(for: target, named: "objc_msgSend")
        }

        private static let classSymbolPrefix = "_OBJC_CLASS_$_"

        /// The eight bytes at `address` when it lies inside a `__TEXT` literal
        /// section (`__const`, `__literal4/8/16`): read-only data the linker never
        /// fixes up, so the bytes on disk are the constant the code loads. Nil
        /// anywhere else, including every writable or fixup-bearing section,
        /// where the on-disk bytes are not what runs.
        func literalWord(at address: UInt64) -> UInt64? {
            literalBits(at: address, bytes: 8)
        }

        /// A scalar literal at its load width. Section and segment bounds are
        /// checked by subtraction so an untrusted address cannot wrap an end.
        func literalBits(at address: UInt64, bytes count: Int) -> UInt64? {
            guard [2, 4, 8].contains(count) else { return nil }
            let width = UInt64(count)
            let literalSections: Set<String> = ["__const", "__literal4", "__literal8", "__literal16"]
            guard let section = machO.sections64.first(where: {
                $0.segmentName == "__TEXT" && literalSections.contains($0.sectionName)
                    && $0.layout.addr <= address && $0.layout.size >= width
                    && address - $0.layout.addr <= $0.layout.size - width
            }), section.layout.nreloc == 0 else { return nil }
            switch section.flags.type {
            case .zerofill?, .gb_zerofill?, .thread_local_zerofill?: return nil
            default: break
            }
            guard let segment = machO.segments64.first(where: {
                $0.segmentName == "__TEXT" && !$0.initialProtection.contains(.write)
                    && $0.layout.vmaddr <= address && $0.layout.vmsize >= width
                    && address - $0.layout.vmaddr <= $0.layout.vmsize - width
            }) else { return nil }
            let offset: Int
            if machO.isLoadedFromDyldCache {
                // Slidable mappings may encode pointers rather than literal bits.
                guard let mapping = machO.fullCache?.mappingAndSlideInfo(for: address),
                      mapping.layout.slideInfoFileSize == 0,
                      mapping.layout.address <= address, mapping.layout.size >= width,
                      address - mapping.layout.address <= mapping.layout.size - width else { return nil }
                offset = machO.resolveOffset(at: address)
            } else {
                let delta = address - segment.layout.vmaddr
                guard segment.layout.filesize >= width,
                      delta <= segment.layout.filesize - width else { return nil }
                let (rawOffset, overflow) = segment.layout.fileoff.addingReportingOverflow(delta)
                guard !overflow, rawOffset <= UInt64(Int.max) - width,
                      !chainedFixups.overlapsPointer(at: rawOffset, bytes: count, in: machO)
                else { return nil }
                offset = Int(rawOffset)
            }
            guard let bytes: [UInt8] = try? machO.readElements(
                offset: offset, numberOfElements: count
            ), bytes.count == count else { return nil }
            return bytes.enumerated().reduce(UInt64(0)) { $0 | (UInt64($1.element) << (8 * UInt64($1.offset))) }
        }

        /// The imported symbol a slot binds to, via the chained-fixup imports.
        private func boundSymbol(at slot: UInt64) -> String? {
            guard let fileOffset = machO.fileOffset(of: slot) else { return nil }
            return chainedFixups.symbol(at: UInt64(fileOffset), in: machO)
        }

        /// Every chained-fixup bind and rebase of the image, by file offset,
        /// built on the first lookup and shared by every copy of the resolver.
        let chainedFixups = ChainedFixupTable()

        /// This image's enum metadata accessors, read from its descriptors
        /// on the first lookup and shared by every copy of the resolver.
        let enumAccessors = MetadataSymbolizer.EnumAccessorIndex()

        /// `@"literal"` for a `__cfstring` entry.
        ///
        /// Layout is `struct __NSConstantString { void *isa; int32 flags; int32 _;
        /// const char *str; long length; }`, so the character pointer sits at
        /// +16 — and is itself rebased, not a literal on-disk pointer.
        ///
        /// The flags word at +8 says how the characters are stored and the
        /// length at +24 how many there are: 0x7c8, that many bytes; 0x7d0,
        /// that many UTF-16 code units (in `__ustring`). Read as a C string, a
        /// UTF-16 literal stopped at its first zero byte, `@"héllo"` rendering
        /// `@"h"`, and `@"a\0b"` (ASCII flags, length 3) `@"a"`. Any other
        /// flags, or bytes that do not account for the length, decline.
        func cfString(at address: UInt64) -> String? {
            guard cfStringRange?.contains(address) == true,
                  let target = pointerTarget(at: address &+ 16)
            else { return nil }
            func read<T: FixedWidthInteger>(_ at: UInt64, as type: T.Type) -> T? {
                guard let offset = machO.fileOffset(of: at), offset <= Int.max else { return nil }
                return UnrecordedTypes.read(Int(offset), as: type, in: machO)
            }
            // Without the header's own words (a dyld-cache image whose file
            // offsets do not reach them), the C string is all there is.
            guard let flags = read(address &+ 8, as: UInt32.self),
                  let length = read(address &+ 24, as: UInt64.self)
            else { return readCString(at: target).map { "@\"\($0)\"" } }
            guard length <= 4096 else { return nil }
            switch flags & 0xffff {
            case 0x7c8:
                let bytes = (0 ..< length).compactMap { read(target &+ $0, as: UInt8.self) }
                guard bytes.count == Int(length), read(target &+ length, as: UInt8.self) == 0,
                      let text = String(bytes: bytes, encoding: .utf8)
                else { return nil }
                return "@\"\(Self.literalText(text))\""
            case 0x7d0:
                let units = (0 ..< length).compactMap { read(target &+ 2 &* $0, as: UInt16.self) }
                guard units.count == Int(length) else { return nil }
                // Strictly: an unpaired surrogate declines rather than
                // becoming U+FFFD.
                var text = "", decoder = UTF16(), iterator = units.makeIterator()
                decoding: while true {
                    switch decoder.decode(&iterator) {
                    case .scalarValue(let scalar): text.unicodeScalars.append(scalar)
                    case .emptyInput: break decoding
                    case .error: return nil
                    }
                }
                return "@\"\(Self.literalText(text))\""
            default:
                return nil
            }
        }

        /// A CFString's text, escaped, cut after 48 characters as C strings are.
        private static func literalText(_ text: String) -> String {
            text.count > 48 ? escapedLiteralText(String(text.prefix(48))) + "…" : escapedLiteralText(text)
        }

        /// A printable C string, crossing subcaches when needed.
        private func readCString(at address: UInt64) -> String? {
            if let cacheReader { return cacheReader.cString(at: address).flatMap(Self.printableLiteralText) }
            return Self.cString(at: address, in: machO, ranges: fileRanges)
        }

        func name(at target: UInt64) -> String? {
            if let name = names[target] { return name }
            // A direct reference to a uniqued selector string — how a shared-cache
            // image names the selector it's about to send.
            if let selector = selectors.byStringAddress[target] { return "@selector(\(selector))" }
            if let literal = cfString(at: target) { return literal }
            if stringRanges.contains(where: { $0.contains(target) }),
               let string = Self.cString(at: target, in: machO, ranges: fileRanges) {
                return "\"\(string)\""
            }
            if let string = Self.rawCString(at: target, in: machO, ranges: fileRanges), !string.isEmpty,
               let demangled = demangleSymbol(string) {
                return demangled
            }
            return nil
        }

        /// The quoted text of a Swift literal of 16 bytes or more, given the
        /// address its String object word holds.
        ///
        /// At -O such a literal is the pair (count and flags, `(address − 32) |
        /// 1<<63`): the object word points 32 bytes before the bytes, where
        /// the native-string header would sit. Naming the address itself quoted
        /// whatever C string the linker placed there, another literal or the
        /// tail of one: a compare against one literal rendered a different one,
        /// and on one app 0 of 151 such sites showed the true text. With
        /// `count`, the bytes must be exactly that long.
        func swiftLargeStringLiteral(objectAddress: UInt64, count: Int? = nil) -> String? {
            let (target, overflow) = objectAddress.addingReportingOverflow(32)
            guard !overflow else { return nil }
            return swiftStringLiteral(at: target, count: count)
        }

        /// The quoted text of a Swift literal's bytes at `target`: a NUL-ended
        /// run in a string section, or in `__TEXT,__const` when `count` says
        /// how long it is, and exactly that long. With `isASCII`, the bytes
        /// must agree with the flag the compiler computed for them.
        func swiftStringLiteral(at target: UInt64, count: Int?, isASCII: Bool? = nil) -> String? {
            let constantRanges: [Range<UInt64>] = count == nil ? [] : machO.sections.compactMap {
                guard $0.segmentName == "__TEXT", $0.sectionName == "__const" else { return nil }
                return UInt64($0.address)..<(UInt64($0.address) + UInt64($0.size))
            }
            guard let range = (stringRanges + constantRanges).first(where: { $0.contains(target) }),
                  let length = count ?? Self.rawCString(at: target, in: machO, ranges: fileRanges)?.utf8.count,
                  length > 0, UInt64(length) < range.upperBound - target,
                  fileRanges.map({ $0.holdsBytes(at: target, count: length + 1) }) ?? true,
                  let bytes: [UInt8] = try? machO.readElements(offset: machO.resolveOffset(at: target), numberOfElements: length + 1),
                  bytes.count == length + 1, bytes.last == 0,
                  isASCII.map({ Self.bytes(bytes.dropLast(), agreeWithASCIIFlag: $0) }) ?? true,
                  let raw = String(bytes: bytes.dropLast(), encoding: .utf8)
            else { return nil }
            // Count UTF-8 bytes, not characters; retain combining sequences and
            // pooled suffix addresses. A Swift literal can contain NUL, so a
            // C-string scan is insufficient when the representation gives a
            // byte count. Escape the complete value instead of truncating it
            // into a different literal.
            return "\"\(Self.escapedLiteralText(raw))\""
        }

        /// Whether a literal's bytes are ASCII exactly when the compiler's
        /// `isASCII` flag says so. A disagreement means the bytes are not that
        /// literal's.
        static func bytes(_ bytes: some Sequence<UInt8>, agreeWithASCIIFlag isASCII: Bool) -> Bool {
            bytes.allSatisfy { $0 < 0x80 } == isASCII
        }

        /// A literal's text with each character a reader would take for
        /// syntax escaped, so the rendered `"…"` spells exactly these
        /// characters. Unescaped, the bytes `c\nd` rendered `"c\nd"`, which
        /// reads as a newline, and `a"b` rendered `"a"b"`, which does not
        /// parse. For printable ASCII, the only text a C string renders, the
        /// escapes are C's as well.
        static func escapedLiteralText(_ raw: String) -> String {
            var text = ""
            for scalar in raw.unicodeScalars {
                switch scalar.value {
                case 0: text += "\\0"
                case 9: text += "\\t"
                case 10: text += "\\n"
                case 13: text += "\\r"
                case 34: text += "\\\""
                case 92: text += "\\\\"
                case 1...31, 127, 0x2028, 0x2029: text += "\\u{\(String(scalar.value, radix: 16))}"
                default: text.unicodeScalars.append(scalar)
                }
            }
            return text
        }

        /// `→ name` form for inline operand annotation.
        func reference(at target: UInt64) -> String? { name(at: target).map { "→ \($0)" } }

        /// Name for a direct call/branch *code* target — a recovered function or
        /// descriptor in this image. Unlike `name(at:)` it does not fall back to
        /// string/data interpretations (a branch target is code, never a
        /// cstring), so it never invents a spurious name for a call.
        func callTargetName(at target: UInt64) -> String? { names[target] }

        func nonThrowingABIContract(at target: UInt64, named callee: String) -> Bool {
            guard ValueTracer.hasKnownNonThrowingABIName(callee) else { return false }
            return nonThrowingABIFunctions[target]?.permitsNonThrowingABI(named: callee) == true
                || cacheSymbols?.nonThrowingABIContract(forCallTarget: target, named: callee) == true
        }

        func nonThrowingABIContract(for value: AbstractValue, named callee: String) -> Bool {
            guard ValueTracer.hasKnownNonThrowingABIName(callee) else { return false }
            switch value {
            case .address(let target), .immediate(let target):
                return nonThrowingABIContract(at: target, named: callee)
            case .loaded(let slot):
                guard holdsFixedPointer(at: slot) else { return false }
                if let target = pointerTarget(at: slot) { return nonThrowingABIContract(at: target, named: callee) }
                guard let offset = machO.fileOffset(of: slot) else { return false }
                return chainedFixups.validatedFunctionReference(at: UInt64(offset), in: machO)?
                    .permitsNonThrowingABI(named: callee) == true
            case .loadedThrough(let slot, let offset):
                guard offset >= 0, holdsFixedPointer(at: slot), let object = pointerTarget(at: slot) else { return false }
                let field = object &+ UInt64(offset)
                guard holdsFixedPointer(at: field), let target = pointerTarget(at: field) else { return false }
                return nonThrowingABIContract(at: target, named: callee)
            default: return false
            }
        }

        func namedABIContract(at target: UInt64, named callee: String) -> Bool {
            return nonThrowingABIFunctions[target]?.permitsNamedABI(named: callee) == true
                || cacheSymbols?.namedABIContract(forCallTarget: target, named: callee) == true
        }

        func namedABIContract(for value: AbstractValue, named callee: String) -> Bool {
            switch value {
            case .address(let target), .immediate(let target):
                return namedABIContract(at: target, named: callee)
            case .loaded(let slot):
                guard holdsFixedPointer(at: slot) else { return false }
                if let target = pointerTarget(at: slot) { return namedABIContract(at: target, named: callee) }
                guard let offset = machO.fileOffset(of: slot) else { return false }
                return chainedFixups.validatedFunctionReference(at: UInt64(offset), in: machO)?
                    .permitsNamedABI(named: callee) == true
            case .loadedThrough(let slot, let offset):
                guard offset >= 0, holdsFixedPointer(at: slot), let object = pointerTarget(at: slot) else { return false }
                let field = object &+ UInt64(offset)
                guard holdsFixedPointer(at: field), let target = pointerTarget(at: field) else { return false }
                return namedABIContract(at: target, named: callee)
            default: return false
            }
        }

        func arcIdentityContract(at target: UInt64, named callee: String) -> Bool {
            arcFunctions[target]?.permitsARCIdentity(named: callee) == true
                || cacheSymbols?.arcIdentityContract(forCallTarget: target, named: callee) == true
        }

        func arcIdentityContract(for value: AbstractValue, named callee: String) -> Bool {
            guard DisassembledFunction.isARCReferenceHelper(callee) else { return false }
            switch value {
            case .address(let target), .immediate(let target):
                return arcIdentityContract(at: target, named: callee)
            case .loaded(let slot):
                guard holdsFixedPointer(at: slot) else { return false }
                if let target = pointerTarget(at: slot) { return arcIdentityContract(at: target, named: callee) }
                guard let offset = machO.fileOffset(of: slot) else { return false }
                return chainedFixups.arcFunction(at: UInt64(offset), in: machO)?.permitsARCIdentity(named: callee) == true
            case .loadedThrough(let slot, let offset):
                guard offset >= 0, holdsFixedPointer(at: slot), let object = pointerTarget(at: slot) else { return false }
                let field = object &+ UInt64(offset)
                guard holdsFixedPointer(at: field), let target = pointerTarget(at: field) else { return false }
                return arcIdentityContract(at: target, named: callee)
            default: return false
            }
        }

        /// A function target proven by an abstract register value. The concrete
        /// address is present for in-image rebases/direct addresses; a GOT bind
        /// can still supply an imported function name without an in-image VM
        /// address, improving pseudocode while honestly remaining absent from
        /// the address-based call graph.
        func indirectCallTarget(for value: AbstractValue) -> (address: UInt64?, name: String)? {
            switch value {
            case .address(let target), .immediate(let target):
                return callTargetName(at: target).map { (target, $0) }
            case .loaded(let slot):
                // A load reads what the slot holds when the call runs. Only a
                // slot the program cannot store to still holds its fixup's
                // value then; a writable global's rebase or bind is where it
                // starts (`next = other`).
                guard holdsFixedPointer(at: slot) else { return nil }
                if let target = pointerTarget(at: slot) {
                    if let name = witnessName(at: target, loadedFrom: slot)
                        ?? callTargetName(at: target)
                        ?? cacheSymbols?.name(forCallTarget: target) {
                        return (target, name)
                    }
                }
                return loadedName(at: slot).map { (nil, $0) }
            case .loadedThrough(let slot, let offset):
                // Two loads the image's own bytes fix: the pointer in `slot`,
                // then the pointer at `offset` in what it points to, each a
                // rebase in read-only memory. `ldur x8, [meta, #-0x8]; ldr x8,
                // [x8, #0x28]; blr x8` reads a type's value-witness table and
                // calls its assignWithTake, named as its symbol demangles.
                guard offset >= 0, holdsFixedPointer(at: slot), let object = pointerTarget(at: slot) else { return nil }
                let field = object &+ UInt64(offset)
                guard holdsFixedPointer(at: field), let target = pointerTarget(at: field),
                      let name = callTargetName(at: target) ?? cacheSymbols?.name(forCallTarget: target)
                else { return nil }
                return (target, name)
            default:
                return nil
            }
        }

        func importedFunction(at target: UInt64) -> ImportedFunctionReference? {
            importedStubFunctions[target]
        }

        /// Whether the loader binds `slot` to an enum's type metadata: the
        /// bound symbol's mangling carries the nominal kind (`$s…ON`, or a
        /// bound generic enum's `$sSiSgN`). A slot the program can rewrite
        /// never gets here: the witness is named for a loaded metadata only
        /// through `loadedName(at:)`, which refuses such a slot
        /// (`anEnumBoundIntoAWritableSlotIsNoEvidenceIfPresent`).
        func bindsEnumMetadata(at slot: UInt64) -> Bool {
            guard let symbol = boundSymbol(at: slot) else { return false }
            return Disassembler.namesEnumMetadata(symbol, accessor: false)
        }

        /// Whether the function at `target` is an enum's metadata accessor:
        /// an import whose stub's symbol says so (`$s…OMa`), or the accessor
        /// one of this image's enum descriptors points at.
        func returnsEnumMetadata(accessorAt target: UInt64) -> Bool {
            if let imported = importedFunction(at: target) {
                return Disassembler.namesEnumMetadata(imported.rawSymbol, accessor: true)
            }
            return enumAccessors.contains(target, in: machO)
        }

        func importedFunction(for value: AbstractValue) -> ImportedFunctionReference? {
            switch value {
            case .address(let target), .immediate(let target):
                return importedFunction(at: target)
            case .loaded(let slot):
                guard holdsFixedPointer(at: slot), let offset = machO.fileOffset(of: slot) else { return nil }
                return chainedFixups.importedFunction(at: UInt64(offset), in: machO)
            default:
                return nil
            }
        }

        /// Writable sections whose pointers only dyld and the Objective-C
        /// runtime set: class, superclass and protocol references, and the
        /// symbol pointer tables.
        private static let loaderOwnedPointerSections: Set<String> = [
            "__objc_classrefs", "__objc_superrefs", "__objc_protorefs",
            "__got", "__auth_got", "__la_symbol_ptr", "__nl_symbol_ptr",
        ]

        /// Whether the program cannot change the pointer in `slot`: it is
        /// read-only after fixups (`holdsFixedPointer`), or in a section only
        /// the loader and the runtime write.
        func holdsLoaderOwnedPointer(at slot: UInt64) -> Bool {
            if holdsFixedPointer(at: slot) { return true }
            return machO.sections.contains {
                UInt64($0.address) <= slot && slot - UInt64($0.address) < UInt64($0.size)
                    && Self.loaderOwnedPointerSections.contains($0.sectionName)
            }
        }

        /// Whether `slot` holds its fixup's value whenever code loads it: it
        /// lies in a segment dyld makes read-only once fixups are applied
        /// (`SG_READ_ONLY`, or by name `__DATA_CONST` and `__AUTH_CONST`,
        /// where the linker puts GOTs, witness tables and other constant
        /// pointers). A dyld-cache slot outside this image's segments (a
        /// coalesced GOT) is judged by the cache mapping that holds it.
        /// Anything else is writable, and its initial bytes are only what
        /// the program starts with.
        func holdsFixedPointer(at slot: UInt64) -> Bool {
            if let segment = machO.segments64.first(where: {
                let start = UInt64($0.virtualMemoryAddress)
                return start <= slot && slot - start < UInt64($0.virtualMemorySize)
            }) {
                return segment.flags.contains(.read_only)
                    || segment.segmentName == "__DATA_CONST" || segment.segmentName == "__AUTH_CONST"
            }
            guard machO.isLoadedFromDyldCache, let mapping = machO.fullCache?.mappingAndSlideInfo(for: slot)
            else { return false }
            return !mapping.flags.isDisjoint(with: [.constData, .readOnlyData, .constTproData])
        }

        /// VM address held by a rebased pointer slot. Full-dyld-cache and
        /// standalone Mach-O resolvers intentionally return different spaces.
        private func pointerTarget(at slot: UInt64) -> UInt64? {
            if machO.isLoadedFromDyldCache, let full = machO.fullCache,
               let fileOffset = full.fileOffset(of: slot) {
                return full.resolveRebase(at: fileOffset)
            }
            guard let fileOffset = machO.fileOffset(of: slot),
                  let runtimeOffset = machO.isLoadedFromDyldCache
                    ? machO.resolveRebase(at: UInt64(fileOffset))
                    : chainedFixups.rebaseTarget(at: UInt64(fileOffset), in: machO)
            else { return nil }
            return machO.address(forOffset: 0) &+ runtimeOffset
        }

        /// The C string at `target`. A standalone image is read only through
        /// the bytes its file holds there (`fileBackedCString`): MachOKit maps
        /// a zero-fill address past the end of the file, and `readString`'s
        /// `strlen` then ran off the mapping (SIGSEGV on Prime Video, from an
        /// `adrp` to a `__common` global, in some runs and not others).
        static func rawCString(at target: UInt64, in machO: MachOFile, ranges: FileBackedRanges?) -> String? {
            if let ranges { return machO.fileBackedCString(at: target, ranges: ranges) }
            guard let fileOffset = machO.fileOffset(of: target) else { return nil }
            return try? machO.readString(offset: Int(fileOffset))
        }

        private static func cString(at target: UInt64, in machO: MachOFile, ranges: FileBackedRanges?) -> String? {
            rawCString(at: target, in: machO, ranges: ranges).flatMap(printableLiteralText)
        }

        /// A C string's text for a rendered literal: printable ASCII, tab,
        /// newline and carriage return, escaped, and cut after 48 characters
        /// with `…`, which no such string contains. Nil for an empty string or
        /// any other byte. Printable-only, `printf("%d\n", x)` read
        /// `printf(0x1000004bc, x)`: most format strings end in a newline.
        static func printableLiteralText(_ s: String) -> String? {
            guard !s.isEmpty, s.unicodeScalars.allSatisfy({
                ($0.value >= 0x20 && $0.value < 0x7f) || [9, 10, 13].contains($0.value)
            }) else { return nil }
            return s.count > 48 ? escapedLiteralText(String(s.prefix(48))) + "…" : escapedLiteralText(s)
        }
    }

    /// The chained fixups of one standalone image, by file offset: the import
    /// each bind names and the runtime offset each rebase targets.
    ///
    /// MachOKit's `resolveBind(at:)` materialises every pointer of every
    /// segment's chains and searches them linearly (its `imports` recomputed
    /// on each access), and `resolveRebase(at:)` walks every page chain of the
    /// segment until it meets the offset: each lookup costs a walk of the
    /// image or segment. Argument rendering asks once per loaded slot. On Fiery
    /// Feeds `xrefs`, `sample` put 7,903 of 13,878 analysis samples under
    /// `loadedName(at:)` (binds), and, once that was fixed, 1,748 of 8,875 under
    /// `pointerTarget(at:)` (rebases). The table answers as MachOKit does (the
    /// first segment whose chain holds the offset decides; a rebase there is
    /// no bind and a bind no rebase) after one walk. Built lazily, so an image
    /// that never asks never walks its chains, as before.
    final class ChainedFixupTable: @unchecked Sendable {
        private let lock = NSLock()
        private var binds: [UInt64: String] = [:]
        private var arcFunctions: [UInt64: RuntimeFunctionReference] = [:]
        private var legacyStrongFunctions: [UInt64: RuntimeFunctionReference] = [:]
        private var legacyLazyEntries: [UInt64: Int] = [:]
        private var legacyLazyValidity: [UInt64: Bool] = [:]
        /// Each strong two-level import's raw symbol and library, by fixup
        /// file offset, for a consumer that checks an import's origin.
        private var importedFunctions: [UInt64: ImportedFunctionReference] = [:]
        /// How each signed bind is signed, by slot file offset.
        private var bindSignatures: [UInt64: RuntimeFunctionReference.PointerSignature] = [:]
        private var recordsSignatures = false
        private var rebases: [UInt64: UInt64] = [:]
        private var unresolved: Set<UInt64> = []
        private var built = false

        func symbol(at fileOffset: UInt64, in machO: MachOFile) -> String? {
            lock.lock()
            defer { lock.unlock() }
            build(machO)
            return binds[fileOffset]
        }

        func importedFunction(at fileOffset: UInt64, in machO: MachOFile) -> ImportedFunctionReference? {
            lock.lock()
            defer { lock.unlock() }
            build(machO)
            return importedFunctions[fileOffset]
        }

        /// Strong, zero-addend two-level function identity, including the
        /// initial helper path of a legacy lazy import. No name classification
        /// here: each consumer validates the ABI it intends to use.
        /// Whether the island's branch authenticates as the bind at its
        /// slot is signed. Only a chained-fixup image records a signature;
        /// with opcode binds there is nothing to hold the island to.
        func islandAuthenticates(_ instructions: [Instruction], slot: UInt64, fileOffset: UInt64,
                                 in machO: MachOFile) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            build(machO)
            guard recordsSignatures else { return true }
            return RuntimeFunctionReference.islandAuthenticates(
                instructions, slot: slot, signedAs: bindSignatures[fileOffset])
        }

        func validatedFunctionReference(at fileOffset: UInt64, in machO: MachOFile) -> RuntimeFunctionReference? {
            lock.lock()
            defer { lock.unlock() }
            build(machO)
            if let entry = legacyLazyEntries[fileOffset] {
                let valid: Bool
                if let cached = legacyLazyValidity[fileOffset] { valid = cached }
                else {
                    valid = legacyLazyStubMatches(slot: fileOffset, entry: entry, in: machO)
                    legacyLazyValidity[fileOffset] = valid
                }
                if !valid { return nil }
            }
            if let reference = importedFunctions[fileOffset] {
                return RuntimeFunctionReference(rawSymbol: reference.rawSymbol, libraryName: reference.libraryName)
            }
            return legacyStrongFunctions[fileOffset]
        }

        func arcFunction(at fileOffset: UInt64, in machO: MachOFile) -> RuntimeFunctionReference? {
            lock.lock()
            defer { lock.unlock() }
            build(machO)
            if let entry = legacyLazyEntries[fileOffset] {
                let valid: Bool
                if let cached = legacyLazyValidity[fileOffset] { valid = cached }
                else {
                    valid = legacyLazyStubMatches(slot: fileOffset, entry: entry, in: machO)
                    legacyLazyValidity[fileOffset] = valid
                }
                if !valid { return nil }
            }
            return arcFunctions[fileOffset]
        }

        func rebaseTarget(at fileOffset: UInt64, in machO: MachOFile) -> UInt64? {
            lock.lock()
            defer { lock.unlock() }
            build(machO)
            return rebases[fileOffset]
        }

        /// Every rebase, slot file offset to target runtime offset.
        func allRebases(in machO: MachOFile) -> [UInt64: UInt64] {
            lock.lock()
            defer { lock.unlock() }
            build(machO)
            return rebases
        }

        /// Reject every byte of a chained pointer, including a narrow load
        /// starting inside it. Unresolved entries are not literal data either.
        func overlapsPointer(at fileOffset: UInt64, bytes: Int, in machO: MachOFile) -> Bool {
            guard (1...8).contains(bytes) else { return true }
            lock.lock()
            defer { lock.unlock() }
            build(machO)
            let (end, overflow) = fileOffset.addingReportingOverflow(UInt64(bytes))
            guard !overflow else { return true }
            let start = fileOffset - min(fileOffset, 7)
            for offset in start..<end {
                if binds[offset] != nil || rebases[offset] != nil || unresolved.contains(offset) { return true }
            }
            return false
        }

        private static func arcName(_ name: String) -> String {
            name.hasPrefix("_") ? String(name.dropFirst()) : name
        }

        /// Whether an import's own addend is zero, read from its raw field.
        /// MachOKit's `addend` converts the 64-bit form to `Int` and traps on
        /// one with the top bit set, which the direct retain/release runtime
        /// binds (`__swift_retainRelease_slowpath_mask_v1 + 0x8000000000000000`).
        private static func addendIsZero(_ entry: DyldChainedImport) -> Bool {
            switch entry {
            case .general: true
            case let .addend(info): info.layout.addend == 0
            case let .addend64(info): info.layout.addend == 0
            }
        }

        private func build(_ machO: MachOFile) {
            guard !built else { return }
            built = true
            guard let fixups = machO.dyldChainedFixups else {
                buildLegacyBindings(machO)
                for (offset, target) in ChainedRebases.opcodeTargets(in: machO) ?? [:] {
                    rebases[UInt64(offset)] = target
                }
                return
            }
            guard let startsInImage = fixups.startsInImage else { return }
            recordsSignatures = true
            let imports = fixups.imports
            var seen: Set<UInt64> = []
            for segment in fixups.startsInSegments(of: startsInImage) {
                for pointer in fixups.pointers(of: segment, in: machO) {
                    let offset = UInt64(pointer.offset)
                    guard seen.insert(offset).inserted else { continue }
                    if pointer.fixupInfo.rebase != nil {
                        if let target = pointer.rebaseTargetRuntimeOffset(for: machO) {
                            rebases[offset] = target
                        } else {
                            unresolved.insert(offset)
                        }
                    } else if pointer.fixupInfo.bind != nil,
                              let (ordinal, pointerAddend) = pointer.bindOrdinalAndAddend(for: machO),
                              imports.indices.contains(ordinal),
                              let name = fixups.symbolName(for: imports[ordinal].info.nameOffset) {
                        binds[offset] = name
                        if let signed = pointer.fixupInfo.bind as? DyldChainedPtrArm64eAuthBind {
                            bindSignatures[offset] = .init(key: UInt8(signed.layout.key),
                                addressDiversified: signed.layout.addrDiv != 0, diversity: UInt16(signed.layout.diversity))
                        } else if let signed = pointer.fixupInfo.bind as? DyldChainedPtrArm64eAuthBind24 {
                            bindSignatures[offset] = .init(key: UInt8(signed.layout.key),
                                addressDiversified: signed.layout.addrDiv != 0, diversity: UInt16(signed.layout.diversity))
                        }
                        let entry = imports[ordinal].info
                        let entryAddendIsZero = Self.addendIsZero(imports[ordinal])
                        if DisassembledFunction.isARCReferenceHelper(Self.arcName(name)),
                           pointerAddend == 0, entryAddendIsZero, !entry.isWeakImport,
                           let library = Disassembler.externalLibraryName(ordinal: entry.libraryOrdinal, in: machO) {
                            arcFunctions[offset] = RuntimeFunctionReference(rawSymbol: name, libraryName: library)
                        }
                        if pointerAddend == 0, entryAddendIsZero, !entry.isWeakImport,
                           let library = Disassembler.externalLibraryName(ordinal: entry.libraryOrdinal, in: machO) {
                            importedFunctions[offset] = ImportedFunctionReference(rawSymbol: name, libraryName: library)
                        }
                    } else {
                        unresolved.insert(offset)
                    }
                }
            }
        }

        /// Preserve the loader program's end marker, flags and entry offsets.
        /// The BindingSymbol projection alone cannot prove a lazy call target.
        private func buildLegacyBindings(_ machO: MachOFile) {
            guard let normal = LegacyImportBindings.decode(machO.bindOperations?.data ?? Data(), kind: .normal),
                  let lazy = LegacyImportBindings.decode(machO.lazyBindOperations?.data ?? Data(), kind: .lazy),
                  let weak = LegacyImportBindings.decode(machO.weakBindOperations?.data ?? Data(), kind: .weak)
            else { return }
            let segments = Array(machO.segments64)
            var rejected = Set<UInt64>()
            var lazyReferences: [Int: RuntimeFunctionReference] = [:]
            var rejectedEntries = Set<Int>()
            for symbol in normal + lazy + weak {
                guard segments.indices.contains(symbol.segment) else {
                    arcFunctions.removeAll(); legacyStrongFunctions.removeAll(); legacyLazyEntries.removeAll()
                    return
                }
                let segment = segments[symbol.segment]
                let width: UInt64 = symbol.type == 1 ? 8 : 4
                let (address, overflow) = UInt64(segment.virtualMemoryAddress).addingReportingOverflow(symbol.offset)
                let (end, endOverflow) = address.addingReportingOverflow(width - 1)
                guard !overflow, !endOverflow, UInt64(segment.virtualMemorySize) >= width,
                      symbol.offset <= UInt64(segment.virtualMemorySize) - width,
                      let offset = machO.fileOffset(of: address),
                      let last = machO.fileOffset(of: end), UInt64(last) >= UInt64(offset),
                      UInt64(last) - UInt64(offset) == width - 1
                else {
                    arcFunctions.removeAll(); legacyStrongFunctions.removeAll(); legacyLazyEntries.removeAll()
                    return
                }
                let slot = UInt64(offset)
                binds[slot] = symbol.symbol
                guard symbol.type == 1, symbol.addend == 0, !symbol.isWeak,
                      let library = Disassembler.externalLibraryName(ordinal: symbol.libraryOrdinal, in: machO)
                else {
                    rejected.insert(slot)
                    if let entry = symbol.lazyEntry { rejectedEntries.insert(entry) }
                    continue
                }
                let reference = RuntimeFunctionReference(rawSymbol: symbol.symbol, libraryName: library)
                if let previous = legacyStrongFunctions[slot], previous != reference { rejected.insert(slot) }
                legacyStrongFunctions[slot] = reference
                if let entry = symbol.lazyEntry {
                    if let previous = legacyLazyEntries[slot], previous != entry { rejected.insert(slot) }
                    legacyLazyEntries[slot] = entry
                    if let previous = lazyReferences[entry], previous != reference { rejectedEntries.insert(entry) }
                    lazyReferences[entry] = reference
                }
                if DisassembledFunction.isARCReferenceHelper(Self.arcName(symbol.symbol)) { arcFunctions[slot] = reference }
            }
            for slot in rejected {
                arcFunctions.removeValue(forKey: slot)
                legacyStrongFunctions.removeValue(forKey: slot)
            }
            for (slot, entry) in legacyLazyEntries where rejectedEntries.contains(entry) {
                arcFunctions.removeValue(forKey: slot)
                legacyStrongFunctions.removeValue(forKey: slot)
            }
        }

        /// A lazy import first enters its own helper, which must select the
        /// same bind program. Merely finding a bind record at the slot is not
        /// proof that the initial branch reaches that record's function.
        private func legacyLazyStubMatches(slot: UInt64, entry: Int, in machO: MachOFile) -> Bool {
            guard slot <= UInt64(Int.max), entry >= 0, entry <= Int(UInt32.max),
                  let pointer: UInt64 = UnrecordedTypes.read(Int(slot), as: UInt64.self, in: machO),
                  let helper = machO.sections.first(where: {
                      $0.segmentName == "__TEXT" && $0.sectionName == "__stub_helper"
                          && $0.address >= 0 && $0.size >= 36
                          && pointer >= UInt64($0.address) && pointer - UInt64($0.address) <= UInt64($0.size - 12)
                  }) else { return false }
            let start = UInt64(helper.address)
            guard pointer >= start + 24, (pointer - start - 24) % 12 == 0 else { return false }
            func word(at address: UInt64) -> UInt32? {
                guard let offset = machO.fileOffset(of: address), offset <= Int.max else { return nil }
                return UnrecordedTypes.read(Int(offset), as: UInt32.self, in: machO)
            }
            guard word(at: pointer) == 0x18000050, let jump = word(at: pointer + 4),
                  jump & 0xfc000000 == 0x14000000, word(at: pointer + 8) == UInt32(entry)
            else { return false }
            let displacement = Int64(Int32(bitPattern: jump << 6) >> 6) * 4
            guard pointer &+ 4 &+ UInt64(bitPattern: displacement) == start,
                  word(at: start + 8) == 0xa9bf47f0, let engine = CapstoneEngine()
            else { return false }
            let words = (0..<6).compactMap { word(at: start + UInt64($0 * 4)) }
            guard words.count == 6 else { return false }
            let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
            let code = engine.disassemble(Data(bytes), address: start).map {
                Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                            branchTarget: $0.branchTarget, detail: $0.detail)
            }
            guard code.count == 6, code[0].detail?.id == AARCH64_INS_ADRP, code[1].detail?.id == AARCH64_INS_ADD,
                  code[0].detail?.operands.first?.operand.register?.key == "x17",
                  code[0].detail?.operands.first?.operand.register?.widthBits == 64,
                  code[1].detail?.operands.first?.operand.register?.key == "x17",
                  code[1].detail?.operands.first?.operand.register?.widthBits == 64,
                  code[1].detail?.operands.dropFirst().first?.operand.register?.key == "x17",
                  code[1].detail?.operands.dropFirst().first?.operand.register?.widthBits == 64,
                  let binder = RuntimeFunctionReference.pointerSlot(in: Array(code.suffix(3)), startingAt: start + 12),
                  let binderOffset = machO.fileOffset(of: binder),
                  legacyLazyEntries[UInt64(binderOffset)] == nil,
                  let reference = legacyStrongFunctions[UInt64(binderOffset)],
                  reference.rawSymbol == "dyld_stub_binder",
                  reference.libraryName == "/usr/lib/libSystem.B.dylib"
            else { return false }
            return true
        }
    }

    /// Run value tracking on a function and append recovered call arguments
    /// (`args(…)`) to each call instruction.
    /// Standard-library scalar types: a value of one is never a reference or
    /// an address, so never any method's `self` in x20.
    static let plainScalarTypes: Set<String> = [
        "Swift.Int", "Swift.Int8", "Swift.Int16", "Swift.Int32", "Swift.Int64",
        "Swift.UInt", "Swift.UInt8", "Swift.UInt16", "Swift.UInt32", "Swift.UInt64",
        "Swift.Bool", "Swift.Double", "Swift.Float",
    ]

    /// Whether `callee`, a demangled Swift name with its signature, is an
    /// instance member of a type the class index proves a class: such a
    /// member takes `self` in x20. Static members, allocating initializers,
    /// thunks and free functions do not parse to an instance member.
    static func isClassInstanceMember(_ callee: String, classTypeIndex: ClassTypeIndex) -> Bool {
        // A class's initializing entry takes the object it initializes.
        guard DisassembledFunction.signatureKnown(displayName: callee, objcSignature: nil),
              let qualified = qualifiedSelfTypeFromDemangledName(callee) ?? qualifiedInitializedType(callee)
        else { return false }
        return classTypeIndex.isClass(qualified)
    }

    /// A short name for an entry convention's kind, for the probe.
    static func conventionName(_ entry: MethodEntryConvention) -> String {
        switch entry {
        case .swiftInstance: "swift-instance"
        case .objectiveC: "objc"
        case .objectiveCInitializer: "objc-initializer"
        case .swiftFunction: "swift-function"
        case .swiftValueInstance: "swift-value-instance"
        case .asyncFunclet(let base, _): "async-funclet(" + (base.map(conventionName) ?? "none") + ")"
        }
    }

    /// The type whose instance arrives in x20, for one function — or nil, which
    /// is the honest answer for everything that isn't a Swift instance method.
    ///
    /// Two sources, and they are complementary rather than redundant:
    ///
    /// - The **demangled symbol** names the type directly and covers structs and
    ///   enums, whose methods are statically dispatched and have no metadata
    ///   record at all. It dies under `strip -x -S` for anything internal.
    /// - The **vtable index** is metadata and survives stripping completely, but
    ///   only classes have vtables.
    ///
    /// The **index is consulted first**, because it is the only source that
    /// carries `isInstance`. Getting this order wrong is not academic: it made
    /// `Animal.__allocating_init` — a static entry point whose x20 holds the
    /// *metatype* — render `swift_allocObject(self, 32, 7)`, attaching an
    /// instance's identity to a metatype pointer. The vtable knows
    /// (`Animal slot 6, Init, instance=false`); the symbol does not say.
    static func selfType(
        of function: DisassembledFunction,
        selfIndex: SelfTypeIndex,
        fieldMaps: [String: FieldMap],
        classTypeIndex: ClassTypeIndex = ClassTypeIndex()
    ) -> String? {
        // A type whose SIMPLE name collided was dropped from the map by the
        // collision guard, but its QUALIFIED key survives — so a self type counts
        // as resolved when either key reaches a layout. The SIMPLE name is what is
        // returned: `vtableIndex` is keyed by simple name, and only the field-map
        // lookup prefers the qualified key.
        func resolves(_ simpleName: String) -> Bool {
            selfFieldMap(of: function, simpleName: simpleName, fieldMaps: fieldMaps) != nil
        }
        if let binding = selfIndex.binding(for: function.startAddress) {
            // Authoritative, including when it says no. An instance vtable slot
            // proves x20 is self whether or not the type has a layout to name
            // fields from: a class with no stored properties still dispatches
            // through its vtable, and its field reads simply stay unnamed.
            guard binding.isInstance else { return nil }
            return binding.selfTypeName
        }
        if let initialized = classInitializerSelfType(of: function, classTypeIndex: classTypeIndex) {
            return initialized
        }
        guard let fromSymbol = selfTypeFromDemangledName(function.analysisName) else { return nil }
        if resolves(fromSymbol) { return fromSymbol }
        // A class instance member takes self in x20 whether or not the class
        // has a stored property to lay out. A final method has no vtable
        // slot and a property-less class no field map, so neither source
        // above saw `final class Node: NSObject`'s `join`, and its self was
        // never seeded. The qualified name must be a class by metadata:
        // a free function parses to its module, which has no qualified name.
        // The name must be the function's own demangled symbol, with its
        // signature: only that says `static` for a type member. A name
        // metadata gives a stripped body (`SwiftSoup.Evaluator.IsEmpty.method`)
        // does not, and seeding self there lost 25 calls' arguments in one app.
        // A destructor has no signature to show, but is never static: it
        // takes the object it destroys in x20.
        if isSwiftMangled(function.symbol), let name = function.analysisName,
           DisassembledFunction.signatureKnown(displayName: name, objcSignature: nil)
            || name.hasSuffix(".__deallocating_deinit") || name.hasSuffix(".deinit"),
           let qualified = qualifiedSelfTypeFromDemangledName(name),
           classTypeIndex.isClass(qualified) {
            return fromSymbol
        }
        return nil
    }

    /// The class whose new object an initializing entry point receives in
    /// x20, by simple name. `C.__allocating_init` allocates and calls
    /// `C.init` with the object as `self` (SILGenConstructor), and `C.init`
    /// stores through it and returns it: unseeded, its stores read
    /// `mem64[x20 + 0x10] = arg0` and its result `?`.
    ///
    /// The demangled name is the function's own symbol, so `init` against
    /// `__allocating_init` is the mangling's entry kind, not a guess. The
    /// type must be a class by metadata and the result that same type:
    /// a struct's or enum's initializer has no object, a failable one
    /// returns an optional, and a throwing or async one has another exit.
    static func classInitializerSelfType(of function: DisassembledFunction, classTypeIndex: ClassTypeIndex) -> String? {
        guard isSwiftMangled(function.symbol), let name = function.analysisName,
              DisassembledFunction.signatureKnown(displayName: name, objcSignature: nil),
              let split = DisassembledFunction.splitSignature(name), !split.isAsync, !split.isThrowing
        else { return nil }
        guard let qualified = qualifiedInitializedType(name), split.result == qualified,
              classTypeIndex.isClass(qualified)
        else { return nil }
        return qualified.split(separator: ".").last.map(String.init)
    }

    /// The no-payload enum an instance member or witness holds by address in
    /// x20, or nil. A resilient enum's members and every witness of a
    /// non-class protocol take self `@in_guaranteed`, and the swiftself
    /// register carries that address; a frozen or private enum's own members
    /// take the tag in x0 and leave x20 alone. The name cannot tell those
    /// apart, so the body must: x20 read as a load's base before anything
    /// writes it, in the straight line from the entry. x20 holds nothing else
    /// a Swift function dereferences on entry here. A static requirement and
    /// an initializer have a metatype there, and a closure its context; the
    /// name excludes those. Of a no-payload enum the byte at self is its tag,
    /// the case index `EnumCaseIndex` names. A private enum has no qualified
    /// name there (its parent is an anonymous context) and is declined.
    static func swiftEnumSelfType(of function: DisassembledFunction, enumCaseIndex: EnumCaseIndex) -> String? {
        guard function.objcMethod == nil, let name = function.analysisName, isSwiftMangled(function.symbol)
        else { return nil }
        let type: String
        if name.hasPrefix("protocol witness for ") {
            guard !name.hasPrefix("protocol witness for static "),
                  let conformance = name.range(of: " in conformance "),
                  !name[..<conformance.lowerBound].contains(".init("),
                  let colon = name[conformance.upperBound...].range(of: " : ")
            else { return nil }
            type = String(name[conformance.upperBound ..< colon.lowerBound])
        } else {
            guard let qualified = qualifiedSelfTypeFromDemangledName(name) else { return nil }
            type = qualified
        }
        guard enumCaseIndex.isNoPayloadEnum(type) else { return nil }
        for insn in function.instructions {
            guard (insn.controlFlow ?? .sequential) == .sequential, let detail = insn.detail else { return nil }
            if insn.text.hasPrefix("ld"), detail.operands.contains(where: { info in
                if case .memory(let base?, _, _) = info.operand { return base.key == "x20" }
                return false
            }) { return type }
            if detail.writtenRegisterKeys.contains("x20") { return nil }
        }
        return nil
    }

    /// Strip a trailing `(…)` argument list.
    ///
    /// Matched from the end, for two reasons. A tuple argument
    /// (`value(for: (Int, Int))`) means the *first* `(` is not where the
    /// signature starts. And a private member is spelled
    /// `Type.(name in _HASH).setter` — cutting at the first `(` there destroys
    /// the name and loses the type, which is how every private property accessor
    /// in SwiftUI went unnamed.
    static func stripSignature(_ head: String) -> String {
        guard head.hasSuffix(")") else { return head }
        var depth = 0
        for index in head.indices.reversed() {
            if head[index] == ")" {
                depth += 1
            } else if head[index] == "(" {
                depth -= 1
                if depth == 0 { return String(head[..<index]) }
            }
        }
        return head
    }

    /// Demangled names whose x20 is not an instance of the type they mention.
    ///
    /// Checked against the name with its signature already removed, so an
    /// argument label cannot trip them.
    private static let nonInstanceMarkers = [
        "static ",                  // x20 holds the metatype
        "__allocating_init",        // ditto: a static entry point
        " for ",                    // "method descriptor for", "protocol witness for"
        " of ",                     // "dispatch thunk of", "variable initialization expression of"
        "@objc ",                   // an ObjC thunk: self is in x0, not x20
    ]

    /// `sample.Dog.breed.getter : Swift.String` → `Dog`.
    ///
    /// Positional, not a search. A right-to-left scan for "the first component
    /// that happens to be a known type" would resolve
    /// `struct Foo { var Bar: Int }`'s `m.Foo.Bar.getter` to the *type* `Bar`.
    /// Property accessors nest one level deeper than methods —
    /// `Module.Type.property.accessor` vs `Module.Type.method` — so the accessor
    /// kind decides which component is the type.
    ///
    /// The `fieldMaps` membership check at the call site is the backstop:
    /// `sample.run() -> ()` also has a dot, but a module has no field map.
    static func selfTypeFromDemangledName(_ name: String?) -> String? {
        selfTypeComponents(name).map { $0.parts[$0.typeIndex] }
    }

    /// The FULLY-QUALIFIED self type (`Module.Outer.Type`) — the same components
    /// `selfTypeFromDemangledName` takes the last of. This matches the qualified
    /// keys the field-map builder indexes, so a type whose SIMPLE name collided
    /// (and was dropped by the collision guard) still resolves to its OWN map.
    /// Nil when there is no module prefix to qualify with, so the caller falls
    /// back to the simple name rather than inventing a path.
    static func qualifiedSelfTypeFromDemangledName(_ name: String?) -> String? {
        guard let (parts, typeIndex) = selfTypeComponents(name), typeIndex >= 1 else { return nil }
        return parts[0...typeIndex].joined(separator: ".")
    }

    /// The demangled name's context components plus the index of the self type
    /// among them, or nil when the name does not denote an instance member.
    private static func selfTypeComponents(_ name: String?) -> (parts: [String], typeIndex: Int)? {
        guard let name else { return nil }
        // Cut the return clause and property type first, so `foo(a: Dog.Kind)`
        // and `... : Swift.String` are not mined for type names.
        var head = name
        if let arrow = DisassembledFunction.topLevelRange(of: " -> ", in: head) {
            head = String(head[..<arrow.lowerBound])
        }
        let property = head.range(of: " : ")
        if let property { head = String(head[..<property.lowerBound]) }
        head = stripSignature(head)
        guard !nonInstanceMarkers.contains(where: head.contains) else { return nil }

        let parts = head.split(separator: ".").map(String.init)
        // `Type.init(…) -> Type` is an initializer, where `Type.property.init
        // : T` is a property's init accessor. Read as the accessor, a nested
        // type's initializer was a member of the type around it:
        // `Outer.Inner.init` stored `self.first`, a field of Outer. An
        // initializer is no instance member by its name: what it holds in
        // x20 depends on its kind (`classInitializerSelfType`).
        if parts.last == "init", property == nil { return nil }
        // `deinit` is a member of the type, not an accessor of a property:
        // `Mod.Node.deinit` is Node's, and read as an accessor it named the
        // module.
        let accessors: Set<String> = ["getter", "setter", "modify", "read", "init"]
        // `Type.property.accessor` -> the type is 3 from the end.
        // `Type.method`            -> 2 from the end.
        let typeIndex = accessors.contains(parts.last ?? "") ? parts.count - 3 : parts.count - 2
        guard typeIndex >= 0, typeIndex < parts.count else { return nil }
        return (parts, typeIndex)
    }

    /// The field map for a resolved self type, preferring the QUALIFIED key so a
    /// type whose simple name collided still reaches its OWN layout. The qualified
    /// name must denote the same simple type, so a mismatch can never substitute a
    /// different type's map.
    static func selfFieldMap(
        of function: DisassembledFunction,
        simpleName: String,
        fieldMaps: [String: FieldMap]
    ) -> FieldMap? {
        // A qualified self type needs its own descriptor's map: falling back to
        // the simple name could borrow another type's fields. (Recovered from
        // the pre-merge stash 983aa25.)
        if let qualified = qualifiedSelfTypeFromDemangledName(function.analysisName)
            ?? qualifiedInitializedType(function.analysisName) {
            guard qualified.split(separator: ".").last.map(String.init) == simpleName else { return nil }
            return fieldMaps[qualified]
        }
        return fieldMaps[simpleName]
    }

    /// `Module.Type` of `Module.Type.__allocating_init(…) -> Module.Type`:
    /// the class a plain allocating initializer allocates. Nil for a
    /// failable, throwing or async one, whose result is not the class.
    static func qualifiedAllocatedType(_ name: String) -> String? {
        guard let split = DisassembledFunction.splitSignature(name), !split.isAsync, !split.isThrowing else { return nil }
        let member = stripSignature(split.head)
        let allocator = ".__allocating_init"
        guard member.hasSuffix(allocator) else { return nil }
        let qualified = String(member.dropLast(allocator.count))
        return split.result == qualified ? qualified : nil
    }

    /// `Module.Outer.Type` of `Module.Outer.Type.init(…) -> …`: the type an
    /// initializer's name says it initializes. A thunk's or a
    /// specialization's name gives its whole prefix, which is no type.
    static func qualifiedInitializedType(_ name: String?) -> String? {
        guard let name, let split = DisassembledFunction.splitSignature(name) else { return nil }
        let member = stripSignature(split.head)
        let initializer = ".init"
        guard member.hasSuffix(initializer) else { return nil }
        return String(member.dropLast(initializer.count))
    }

    /// Whether a symbol is Swift-mangled, and so uses the Swift calling
    /// convention (`self` in x20, error in x21).
    static func isSwiftMangled(_ symbol: String) -> Bool {
        let bare = symbol.hasPrefix("_") ? String(symbol.dropFirst()) : symbol
        return bare.hasPrefix("$s") || bare.hasPrefix("$S")
    }

    /// The raw (still-mangled) callee symbol from the instruction text, for
    /// calls objdump resolved through a stub or named inline. The reference
    /// index holds *demangled* names, so the mangling — the only reliable
    /// signal that a callee is Swift — has to come from the text.
    private static func rawCalleeSymbol(of insn: Instruction) -> String? {
        if let range = insn.text.range(of: "symbol stub for: ") {
            return String(insn.text[range.upperBound...].prefix { !$0.isWhitespace && $0 != ";" })
        }
        let fields = insn.text.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard fields.count >= 2, fields[1].hasPrefix("_") else { return nil }
        return String(fields[1])
    }

    /// Whether `insn` calls a Swift function.
    private static func isSwiftCall(_ insn: Instruction, swiftTargets: Set<UInt64>) -> Bool {
        if let target = insn.branchTarget, swiftTargets.contains(target) { return true }
        return rawCalleeSymbol(of: insn).map(isSwiftMangled) ?? false
    }

    private static func hasRawSwiftCall(in instructions: [Instruction]) -> Bool {
        instructions.contains {
            // The exact call predicate below only accepts these two manglings.
            // Avoid splitting ordinary instruction text on a non-Swift image.
            ($0.text.contains("$s") || $0.text.contains("$S")) && isSwiftCall($0, swiftTargets: [])
        }
    }

    /// Positive entry-register proofs are consumed by Swift calls and by
    /// signature-derived leading receiver layouts. A signature need not have
    /// Swift mangling or metadata, so `swiftTargets.isEmpty` alone is no proof
    /// that these facts are unused. Any Swift evidence keeps the whole image's
    /// proof dependency graph, including its ordinary argument/helper bodies.
    static func needsEntryRegisterProofs(
        in machO: MachOFile, names: [UInt64: String], folded: [UInt64: [String]], swiftTargets: Set<UInt64>
    ) -> Bool {
        guard swiftTargets.isEmpty, machO.fullCache == nil,
              !machO.sections.contains(where: { $0.sectionName.hasPrefix("__swift") }) else { return true }
        func possibleConsumer(_ name: String) -> Bool {
            isSwiftMangled(name) || DisassembledFunction.splitSignature(name) != nil
        }
        return names.values.contains(where: possibleConsumer)
            || folded.values.contains { $0.contains(where: possibleConsumer) }
    }

    /// Split an Objective-C method symbol (`-[Class sel:with:]`, `+[Class sel]`,
    /// or with a category `-[Class(Cat) sel]`) into its owner name and selector.
    /// Nil for anything that is not an ObjC method symbol.
    private static func objcMethodSymbolParts(_ symbol: String) -> (owner: Substring, selector: Substring)? {
        guard symbol.hasPrefix("-[") || symbol.hasPrefix("+["), symbol.hasSuffix("]") else { return nil }
        let inner = symbol.dropFirst(2).dropLast()
        guard let space = inner.firstIndex(of: " ") else { return nil }
        let owner = inner[..<space]
        let selector = inner[inner.index(after: space)...]
        // A real selector is a run of identifier characters and colons — reject
        // anything with embedded spaces (a demangled Swift name, say).
        guard !owner.isEmpty, !selector.isEmpty, !selector.contains(" ") else { return nil }
        return (owner, selector)
    }

    /// The Objective-C receiver convention implied by a method symbol name, used
    /// when no metadata binding exists. `self` is x0, `_cmd` is x1, and one
    /// explicit argument per selector colon begins at x2 — the same ABI a bound
    /// method gets. Initializer families are detected from selector spelling so
    /// `self = [super init…]` still threads through.
    /// Where an Objective-C method's explicit arguments arrive, from its type
    /// encoding (`ObjCArgumentABI`). Stack locations are kept only for 8-byte
    /// slots; a narrower packed slot's upper bytes belong to nothing.
    ///
    /// A method that takes a struct seeds nothing. Its integer arguments'
    /// registers are known, but a send without a signature lays its own
    /// arguments out by colon position, and a struct the method passes
    /// straight on stays in its registers untouched, so seeding named the
    /// shifted ones: Terminal's `[super initWithContentRect:r styleMask:m
    /// backing:b defer:d]` rendered `initWithContentRect:arg1 styleMask:arg2
    /// backing:arg3`, each one argument off.
    static func objcArgumentLocations(_ method: ObjCMethodBinding) -> [String: Int] {
        guard let types = ObjCArgumentABI.parameterTypes(encoding: method.typeEncoding, argumentCount: method.argumentCount),
              !types.contains(where: { $0.first == "{" }) else { return [:] }
        let locations = ObjCArgumentABI.locations(encoding: method.typeEncoding, argumentCount: method.argumentCount)
        let widths = ObjCArgumentABI.stackSlotWidths(encoding: method.typeEncoding, argumentCount: method.argumentCount)
        return locations.filter { location, _ in !location.hasPrefix("stack@") || widths[location] == 8 }
    }

    /// A direct Objective-C method: its symbol names a method (`-[C sel]` or
    /// `-[C(Category) sel]`) of a class this image defines, its IMP is in
    /// no method list, and some instruction branches straight to it. Every
    /// other method of such a class is listed, in its class's or a
    /// category's list; a direct one is called by its symbol and takes no
    /// `_cmd`. A category IMP added at runtime without metadata is on a
    /// class another image defines, so it is not taken for one.
    ///
    /// The missing list entry is not enough alone. An ordinary IMP named
    /// like a method and installed with `class_addMethod` has none either,
    /// and takes `_cmd`: read as direct, its arguments were one register
    /// early. Nothing branches to that one; its address is only data.
    static func isDirectObjCMethod(_ symbol: String, at address: UInt64, in objcIndex: ObjCMetadataIndex) -> Bool {
        isUnlistedObjCMethod(symbol, at: address, in: objcIndex) && objcIndex.isBranchedToDirectly(address)
    }

    /// A method by its symbol, of a class this image defines, whose IMP is
    /// in no method list: a direct method, or an ordinary IMP installed
    /// at runtime. Which one takes more evidence.
    static func isUnlistedObjCMethod(_ symbol: String, at address: UInt64, in objcIndex: ObjCMetadataIndex) -> Bool {
        guard objcIndex.binding(for: address) == nil,
              let className = objcClassName(fromSymbol: symbol) else { return false }
        return objcIndex.classObjectNames.values.contains(className)
    }

    private static func objcEntryFromSymbol(_ symbol: String) -> MethodEntryConvention? {
        guard let (_, selector) = objcMethodSymbolParts(symbol) else { return nil }
        let argumentCount = selector.filter { $0 == ":" }.count
        let isInitializer = selector == "init"
            || (selector.hasPrefix("init") && selector.dropFirst(4).first.map { !$0.isLowercase } == true)
        return isInitializer
            ? .objectiveCInitializer(argumentCount: argumentCount)
            : .objectiveC(argumentCount: argumentCount)
    }

    /// A duplicated runtime class name does not establish object identity.
    static func uniqueObjCClassObject(named name: String, in objects: [UInt64: String]) -> UInt64? {
        var match: UInt64?
        for (address, candidate) in objects where candidate == name {
            guard match == nil else { return nil }
            match = address
        }
        return match
    }

    /// The conventional family ignores leading underscores and uses an ASCII
    /// word boundary. A declaration may override this classification.
    private static func isObjCInitFamily(_ selector: String) -> Bool {
        let name = selector.utf8.drop(while: { $0 == UInt8(ascii: "_") })
        guard name.starts(with: "init".utf8) else { return false }
        let lowercases = UInt8(ascii: "a")...UInt8(ascii: "z")
        return name.dropFirst(4).first.map { !lowercases.contains($0) } ?? true
    }

    /// Follow the replacement through all subsequent paths. A retained
    /// carrier for the original receiver must be rebound on the successful
    /// path. A call whose result stays in x0 needs no register copy.
    static func forwardsObjCSuperResultAsSelf(
        at site: UInt64, in function: DisassembledFunction, cfg: FunctionCFG, analysis: FunctionAnalysis
    ) -> Bool {
        let instructions = function.instructions
        // A method may reach an earlier published frame address even when
        // its own ordinary ABI has no incoming stack arguments.
        guard !analysis.objcFrameAddressMayHaveEscaped,
              !(analysis.objcPrivateFrameAddressSpilled && analysis.objcCallMayReadIncomingStack),
              let index = instructions.firstIndex(where: { $0.address == site }),
              let candidate = analysis.callSites[site], candidate.isObjCSuperInitCandidate,
              case .frame(let receiverOffset)? = candidate.arguments.first
        else { return false }
        var originalFrame = analysis.objcOriginalSelfFrame
        originalFrame.append(.init(start: receiverOffset, bytes: 8))

        let base = cfg.blockOfInstruction[index]
        var pending = [base]
        var visited = Set<Int>()
        var sawResult = false
        var sawRebinding = false
        while let blockID = pending.popLast() {
            guard visited.insert(blockID).inserted else { continue }
            let block = cfg.blocks[blockID]
            let start = blockID == base ? index + 1 : block.range.lowerBound
            guard !(start..<block.range.upperBound).contains(where: {
                let instruction = instructions[$0]
                if instruction.detail == nil || analysis.objcSelfReads.contains(instruction.address) {
                    return true
                }
                guard let read = analysis.objcFrameReadEffects[instruction.address] else { return false }
                return analysis.objcOriginalSelfMayBeAnywhereInFrame
                    || originalFrame.contains(where: read.mayInvalidate)
            }) else { return false }
            sawRebinding = sawRebinding || (start..<block.range.upperBound).contains {
                analysis.objcSelfRebindings[instructions[$0].address] == site
            }
            let terminator = instructions[block.terminator]
            if terminator.controlFlow == .return {
                switch analysis.exitValues[terminator.address] {
                case .callResult(site)?: sawResult = true
                case .immediate(0)?: break
                default: return false
                }
            } else {
                guard !block.successorIDs.isEmpty,
                      block.successorIDs.count == block.successorAddresses.count,
                      block.successorIDs.allSatisfy({ $0 > blockID })
                else { return false }
                pending.append(contentsOf: block.successorIDs)
            }
        }
        return sawResult && (!candidate.savesOriginalObjCSelf || sawRebinding)
    }

    /// The owning class name from a method symbol, category suffix stripped
    /// (`-[UILabel(Accessibility) foo]` → `UILabel`), for looking up an ivar
    /// layout the metadata binding didn't provide.
    private static func objcClassName(fromSymbol symbol: String) -> String? {
        guard let (owner, _) = objcMethodSymbolParts(symbol) else { return nil }
        if let paren = owner.firstIndex(of: "(") { return String(owner[..<paren]) }
        return String(owner)
    }

    /// An `x == 0` / `x != 0` comparison — the truthiness/boolean-test form the
    /// structurer's text path already renders well (a BOOL ivar as `if (self->_f)`,
    /// a `cbz` as `if (!x)`). Baking the value tracer's raw comparison over it
    /// would lose that simplification, so those conditions stay with the text path
    /// and only genuine comparisons (`a >= b`, `x < 0`, `x == 5`) are baked.
    static func isTruthinessTest(_ value: AbstractValue) -> Bool {
        guard case .binary(let op, let lhs, let rhs) = value, op == .equal || op == .notEqual
        else { return false }
        // Equality against 0 or 1 is how a Bool is tested (`_enabled == 1`,
        // `x != 0`); ordering against them (`n > 0`) is a real comparison and is
        // still baked.
        func isBooleanConstant(_ operand: AbstractValue) -> Bool {
            operand == .immediate(0) || operand == .immediate(1)
        }
        // A masked value `(X & 0xff)` is a byte / no-payload-enum-tag extraction,
        // not a Bool: `(tag & 0xff) == 1` is an enum-case check (`d == .green`)
        // that must be baked and named, not deferred to the structurer's raw text
        // path. Only an *unmasked* `X == 0/1` is the Bool truthiness idiom.
        func isMaskedByte(_ operand: AbstractValue) -> Bool {
            if case .binary(.bitAnd, _, .immediate(let mask)) = operand { return mask <= 0xff }
            return false
        }
        if isMaskedByte(lhs) || isMaskedByte(rhs) { return false }
        return isBooleanConstant(lhs) || isBooleanConstant(rhs)
    }

    /// The value register a Swift function returns in.
    enum SwiftReturnRegister { case integer, floating }

    /// The result of a class's destroying destructor: the object, in x0.
    /// Its name prints no signature to read that from. Nil for any other
    /// entry, and for a name that is not a Swift symbol's.
    ///
    /// A noncopyable struct's or enum's `deinit` prints the same bare
    /// `T.deinit` and returns nothing. The symbols differ: a class's
    /// destroying destructor is mangled `…Cfd`, a value type's deinit
    /// `…VfD` or `…OfD` (docs/ABI/Mangling.rst, the `fd` and `fD`
    /// entities). Read as a class's, `deinit { _ = bump() }` of a struct
    /// rendered `return bump()`.
    static func destroyingDeinitResult(symbol: String, displayName: String) -> SwiftReturnRegister? {
        isSwiftMangled(symbol) && isClassDestroyingDeinit(symbol: symbol)
            && DisassembledFunction.isDestroyingDeinit(displayName) ? .integer : nil
    }

    /// Whether a call named `T.deinit` reaches a class's destroying
    /// destructor: an import by its symbol, a callee of this image by its
    /// owner being a class here.
    static func reachesClassDeinit(callee: String, importedSymbol: String?, classTypeIndex: ClassTypeIndex) -> Bool {
        if let importedSymbol { return isClassDestroyingDeinit(symbol: importedSymbol) }
        return classTypeIndex.isClass(String(callee.dropLast(".deinit".count)))
    }

    /// Whether a mangled symbol is a class's destroying destructor.
    static func isClassDestroyingDeinit(symbol: String) -> Bool { symbol.hasSuffix("Cfd") }

    /// The demangled result type of a Swift function or property getter, or nil
    /// when it is `Void`, has no demangled signature, or the signature shape
    /// isn't one a single result type can be read from (a `.modify`/`.read`
    /// coroutine, a `with`/`for`-qualified thunk).
    ///
    /// A function/method spells its result after ` -> `; a property *getter*
    /// demangles as `Type.prop.getter : PropType`.
    static func swiftReturnTypeName(of function: DisassembledFunction) -> String? {
        guard function.objcMethod == nil, let name = function.layoutName else { return nil }
        return swiftReturnTypeName(forDemangledName: name)
    }

    /// The name an await's result is given: `awaited<N>`, after the resume
    /// funclet that receives it.
    static func awaitResultName(_ ordinal: Int) -> String { "awaited\(ordinal)" }

    /// `swiftReturnTypeName(of:)` on a bare demangled name (an awaited callee's).
    static func swiftReturnTypeName(forDemangledName fullName: String) -> String? {
        // A protocol witness prints its conformance after the signature
        // (`… : Swift.Int in conformance M.T : Swift.Hashable in M`), and its
        // ` : ` would otherwise be taken for the getter's type separator. The
        // witness returns the requirement's declared type.
        let name = fullName.range(of: " in conformance ").map { String(fullName[..<$0.lowerBound]) } ?? fullName
        let returnType: String
        if let arrow = name.range(of: " -> ", options: .backwards) {
            returnType = String(name[arrow.upperBound...]).trimmingCharacters(in: .whitespaces)
            // The last arrow is the result's only when the result is not itself
            // a function type: `f() -> (Swift.Int) -> Swift.Int` returns a
            // two-word closure, not the Int its last arrow names. A getter of
            // a function-typed property spells the same arrow after its ` : `.
            if let getter = name.range(of: ".getter : "), getter.upperBound <= arrow.lowerBound { return nil }
            if let declared = DisassembledFunction.splitSignature(name)?.result, declared != returnType {
                return nil
            }
        } else if name.hasSuffix(".getter") == false, name.contains(".getter : "),
                  let colon = name.range(of: " : ", options: .backwards) {
            returnType = String(name[colon.upperBound...]).trimmingCharacters(in: .whitespaces)
        } else {
            return nil
        }
        guard !returnType.isEmpty, returnType != "()",
              !returnType.contains(" with "), !returnType.contains(" for ")
        else { return nil }
        return returnType
    }

    /// Which single register a Swift function delivers its result in, inferred
    /// from the demangled return type — or nil when the function is `Void`,
    /// returns a value spanning several registers or an indirect buffer
    /// (`String`, tuples, large structs/existentials), or has no demangled
    /// signature. Restricting to single-register returns is what keeps a stale
    /// `x0`/`v0` from being printed as a fabricated return for a type that isn't
    /// actually returned there.
    static func swiftReturnRegister(
        of function: DisassembledFunction, enumCaseIndex: EnumCaseIndex = EnumCaseIndex(),
        classTypeIndex: ClassTypeIndex = ClassTypeIndex(), cfg: FunctionCFG? = nil
    ) -> SwiftReturnRegister? {
        guard let returnType = Self.swiftReturnTypeName(of: function) else { return nil }
        // The printed type is not the ABI. A closure reabstracted to a generic
        // convention returns even a one-word value through the x8 buffer, and
        // its x0 at `ret` is then whatever the last call left there (measured:
        // a `Dictionary.Values` closure in libswiftObservation rendered
        // `return Dictionary.removeAll(0)`).
        if Self.readsIncomingIndirectResult(function, cfg: cfg) { return nil }
        // An async function's result is delivered through its context's resume
        // function, never in x0/v0 at a `ret`; the same holds for its resume
        // funclets. Its x0 at a `ret` rendered `return swift_task_dealloc()`.
        if let name = function.analysisName,
           DisassembledFunction.splitSignature(name)?.isAsync == true
            || name.contains("resume partial function for ") {
            return nil
        }
        // A value of a type parameter bound to AnyObject is one reference,
        // returned in x0 like any class instance, where an unconstrained
        // one is returned by address (`identity<T: AnyObject>(_ x: T) -> T`
        // is `ptr (ptr, ptr %T)`).
        if let name = function.analysisName, Self.classBoundGenericParameters(of: name).contains(returnType) {
            return .integer
        }
        return swiftReturnRegister(forReturnType: returnType, enumCaseIndex: enumCaseIndex,
                                   classTypeIndex: classTypeIndex)
    }

    /// The type parameters a function's own generic clause binds to
    /// `AnyObject`, by the names its signature prints (`<A, B where A:
    /// AnyObject>` gives A). Only that requirement, spelled whole: a
    /// superclass bound, a protocol that happens to be class-only, and a
    /// member type are not read as one. Empty for a specialization, whose
    /// own clause comes first and names no parameter.
    static func classBoundGenericParameters(of name: String) -> Set<String> {
        guard let signature = DisassembledFunction.splitSignature(name),
              let range = DisassembledFunction.outermostArgumentListRange(of: signature.head)
        else { return [] }
        let declaration = signature.head[..<range.lowerBound].dropLast()
        guard let open = declaration.firstIndex(of: "<"), declaration.hasSuffix(">") else { return [] }
        let clause = declaration[declaration.index(after: open) ..< declaration.index(before: declaration.endIndex)]
        guard let requirements = clause.range(of: " where ") else { return [] }
        let parameters = genericParameterNames(in: signature.head)
        var bound: Set<String> = []
        for requirement in clause[requirements.upperBound...].components(separatedBy: ", ") {
            let sides = requirement.components(separatedBy: ": ")
            if sides.count == 2, sides[1] == "AnyObject", parameters.contains(sides[0]) { bound.insert(sides[0]) }
        }
        return bound
    }

    /// `swiftReturnRegister(of:)` for an awaited callee known only by name.
    static func swiftReturnRegister(forDemangledName name: String) -> SwiftReturnRegister? {
        guard let returnType = Self.swiftReturnTypeName(forDemangledName: name) else { return nil }
        return swiftReturnRegister(forReturnType: returnType)
    }

    /// A tail call forwards an ordinary synchronous Swift scalar result: a
    /// direct branch out of the function, or a `br` whose target the tracer
    /// named (a vtable or pointer-slot callee, left without an edge; one
    /// through self's vtable into this function is `return
    /// self.countdown(n - 1)`). Its pre-branch registers are arguments,
    /// never that result.
    static func scalarTailReturnSites(
        in function: DisassembledFunction,
        enumCaseIndex: EnumCaseIndex = EnumCaseIndex(), classTypeIndex: ClassTypeIndex = ClassTypeIndex(),
        cfg: FunctionCFG? = nil,
        isInImageFunction: (UInt64) -> Bool = { _ in false },
        provenSignature: (_ target: UInt64, _ printedName: String) -> String? = { _, _ in nil }
    ) -> Set<UInt64> {
        func ordinaryHead(_ head: String) -> Bool {
            guard let args = DisassembledFunction.outermostArgumentListRange(of: head) else { return false }
            var name = withoutPrivateDiscriminators(String(head[..<args.lowerBound].dropLast())).trimmingCharacters(in: .whitespaces)
            if name.hasPrefix("static ") { name.removeFirst("static ".count) }
            // A generic function's parameter clause (`dynType<A>`, `metaOf<A
            // where A: AnyObject>`) is not part of its name.
            if name.hasSuffix(">"), let open = name.firstIndex(of: "<") { name = String(name[..<open]) }
            return name.contains(".") && name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }
        }
        // Compute caller ABI eligibility once, not once per external branch.
        guard function.objcMethod == nil,
              let first = function.instructions.first, let last = function.instructions.last,
              let name = function.layoutName.map({ witnessRequirement($0) ?? $0 }),
              let caller = DisassembledFunction.splitSignature(name), !caller.isAsync, !caller.isThrowing,
              ordinaryHead(caller.head),
              let callerRegister = swiftReturnRegister(of: function, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, cfg: cfg)
        else { return [] }
        // An opposite-signedness narrow result consumes the same physical
        // low bits. Its source view is applied by typedReturnValue below;
        // accepting the tail must never turn it into a bare callee value.
        func forwardsResult(_ result: String) -> Bool {
            if caller.result == result { return true }
            let destination = TypeInference.classify(caller.result)
            let source = TypeInference.classify(result)
            return destination.category == .integer && source.category == .integer
                && [8, 16, 32].contains(destination.width ?? 0)
                && source.width == destination.width
        }
        return Set(function.instructions.compactMap { insn in
            guard insn.controlFlow == .branch,
                  insn.branchTarget.map({ $0 < first.address || $0 > last.address }) ?? true,
                  let printed = DisassembledFunction.calleeName(of: insn),
                  // A proven specialization's result is its own: `bump<Double>`
                  // prints `-> A`, and a tail call to it returns a Double.
                  case let name = insn.branchTarget.flatMap({ provenSignature($0, printed) }) ?? printed
            else { return nil }
            if let callee = DisassembledFunction.splitSignature(name) {
                guard !callee.isAsync, !callee.isThrowing, forwardsResult(callee.result),
                      ordinaryHead(callee.head) || signatureSpecializationKeepsResult(callee.head) && ordinaryHead(withoutSpecializationClauses(callee.head))
                else { return nil }
                return insn.address
            }
            // A property getter has no argument list: `String.count.getter :
            // Swift.Int`. Its type is its result.
            if let getter = name.range(of: ".getter : "),
               forwardsResult(name[getter.upperBound...].trimmingCharacters(in: .whitespaces)) {
                return insn.address
            }
            // A C entry point (the SDK or the runtime) that returns one
            // integer register, from a caller that returns one: the branch
            // hands on its x0 (`b swift_getObjectType`).
            // The prototype is the library function's. A function of this
            // image with a C library's name (a vendored `strlen`) is not
            // that function, and its result is unproven: the table is
            // evidence only for a call that leaves the image
            // (`knownArityNameMayHaveTwin`, as argument layout already
            // requires). A narrow, float, void or two-word result is not one
            // whole integer register either.
            if callerRegister == .integer, DisassembledFunction.hasNamedABIContract(insn),
               DisassembledFunction.cPrototype(of: name)?.result == "i",
               !(insn.branchTarget.map(isInImageFunction) == true && DisassembledFunction.knownArityNameMayHaveTwin(name)) {
                return insn.address
            }
            return nil
        })
    }

    /// A protocol witness's requirement, `P4.P.f() -> Swift.Int` of
    /// `protocol witness for P4.P.f() -> Swift.Int in conformance P4.V :
    /// P4.P in P4`: the signature the witness is called with, whose result
    /// it forwards. A witness that tail-calls its member (`ldr x0, [x20];
    /// b V.f`) rendered `V.f(self: ?)` with no `return`. Nil for any other
    /// name.
    static func witnessRequirement(_ name: String) -> String? {
        let prefix = "protocol witness for "
        guard name.hasPrefix(prefix), let conformance = name.range(of: " in conformance ", options: .backwards)
        else { return nil }
        return String(name[name.index(name.startIndex, offsetBy: prefix.count) ..< conformance.lowerBound])
    }

    /// Whether a function signature specialization returns what the
    /// function it specializes returns: its clause rewrites parameters
    /// (dropped, propagated, re-owned) and has no `Return =` entry, which
    /// would change the result's convention. A closure-propagated
    /// specialization (`<Arg[0] = [Closure Propagated : …]> of
    /// M.apply(…) -> Swift.Int`) tail-called for a function returning Int
    /// rendered as a statement, not `return`.
    static func signatureSpecializationKeepsResult(_ head: String) -> Bool {
        let prefix = "function signature specialization <"
        guard head.hasPrefix(prefix), let end = head.range(of: "> of ") else { return false }
        let clause = head[head.index(head.startIndex, offsetBy: prefix.count) ..< end.lowerBound]
        return !clause.contains("Return") && !head[end.upperBound...].hasPrefix("function signature specialization <")
            && !head[end.upperBound...].hasPrefix("generic specialization <")
    }

    static func swiftReturnRegister(
        forReturnType returnType: String, enumCaseIndex: EnumCaseIndex = EnumCaseIndex(),
        classTypeIndex: ClassTypeIndex = ClassTypeIndex()
    ) -> SwiftReturnRegister? {
        // A printed nominal type does not determine its register class: a
        // one-Double struct returns in v0, a two-word struct in x0 and x1, a
        // larger one through x8. Read x0 only for layouts the signature or the
        // image's metadata proves are one integer register (`SwiftLowering`).
        // Defaulting every other type to x0 rendered a stale register as the
        // result (`abiOneDoubleFromInt` returned its callee's Int; recovered
        // from the pre-merge stash 983aa25 with its ABISource execution
        // oracle), and an Optional of a value type, whose nil is a tag or an
        // extra inhabitant, printed nil as `0`.
        switch SwiftLowering.of(returnType, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
        case .oneInteger: .integer
        case .oneFloat: .floating
        default: nil
        }
    }

    /// Which register a Swift callee's whole result is in, from the result
    /// type its name prints (`swiftReturnRegister(forReturnType:)`):
    /// `.notOneRegister` for any type whose layout is not proven one
    /// register, `.unknown` for a callee with no Swift signature or a result
    /// type it cannot read, an async one, or a String (two words, modelled
    /// apart).
    static func callResultBank(
        of callee: String, enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex,
        fieldMaps: [String: FieldMap], cache: CallResultBankCache
    ) -> ValueTracer.CallResultBank {
        cache.bank(for: callee) {
            callResultBank(of: callee, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex,
                           fieldMaps: fieldMaps)
        }
    }

    /// `callResultBank` per callee name, for one image: a pure function of
    /// the name and the image's enum and class indexes, and the tracer asks
    /// at every call on every fixpoint iteration. Lookups only, never
    /// iterated, so the cache cannot change an order.
    final class CallResultBankCache: Sendable {
        private let store = Mutex<[String: ValueTracer.CallResultBank]>([:])

        func bank(for callee: String, compute: () -> ValueTracer.CallResultBank) -> ValueTracer.CallResultBank {
            if let hit = store.withLock({ $0[callee] }) { return hit }
            let bank = compute()
            store.withLock { $0[callee] = bank }
            return bank
        }
    }

    /// Whether a printed type holds a generic parameter (`A`, `B1`) as a
    /// whole token: what `#/(^|[^A-Za-z0-9_.])[A-Z][0-9]*($|[^A-Za-z0-9_])/#`
    /// matches, scanned by hand because a regex literal is parsed again each
    /// time it is evaluated (9.6% of a libSwiftParser run), and a `Regex` is
    /// not `Sendable`, so it cannot be a static. Over `Character`s, like the
    /// regex: an uppercase letter not after a word character or `.`, its
    /// digits, then the end or a non-word character.
    static func containsGenericParameterToken(_ type: String) -> Bool {
        func isWord(_ c: Character) -> Bool { c == "_" || (c.isASCII && (c.isLetter || c.isNumber)) }
        let characters = Array(type)
        for (index, c) in characters.enumerated() where c.isASCII && c.isUppercase {
            if index > 0, isWord(characters[index - 1]) || characters[index - 1] == "." { continue }
            var end = index + 1
            while end < characters.count, characters[end].isASCII, characters[end].isNumber { end += 1 }
            if end == characters.count || !isWord(characters[end]) { return true }
        }
        return false
    }

    static func callResultBank(
        of callee: String, enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex,
        fieldMaps: [String: FieldMap] = [:]
    ) -> ValueTracer.CallResultBank {
        guard !callee.hasPrefix("objc_msgSend") else { return .unknown }
        if let signature = DisassembledFunction.splitSignature(callee) {
            guard !signature.isAsync else { return .unknown }
        } else if !callee.contains(".getter : ") {
            return .unknown
        }
        // A function value is two words, its code in x0 and its context in
        // x1 (`swiftReturnTypeName` reads no type past a second arrow).
        // Neither word alone is the result.
        if let declared = DisassembledFunction.splitSignature(callee)?.result,
           SwiftLowering.isThickFunctionValue(declared) {
            return .notOneRegister
        }
        guard let type = swiftReturnTypeName(forDemangledName: callee) else { return .unknown }
        if twoWordStringTypes.contains(type) || type == "()" || type == "Swift.Never" { return .unknown }
        // A generic parameter's layout is its substitution's: a
        // specialization's printed `A1` may be a UInt in x0.
        if containsGenericParameterToken(type),
           !isNominalResult(type, of: callee) { return .unknown }
        switch swiftReturnRegister(forReturnType: type, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
        case .integer?: return .integer
        case .floating?:
            return scalarFloatingWidth(type).map { .scalarFloating(bits: $0) } ?? .floating
        case nil:
            return oneFieldResultBank(type, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex,
                                      classTypeIndex: classTypeIndex) ?? .notOneRegister
        }
    }

    /// Whether a result type that prints like a generic parameter only
    /// does so through its module's name. A module named `M` or `P3`
    /// makes `M.Pair` start as a parameter does, and its result was then
    /// taken for one register: `makePair(x, 1).a + 5` read
    /// `M.makePair(arg0, 1) + 5`. The module is the one the callee's own
    /// name starts with. A parameter stands alone as a word somewhere in
    /// the callee's name, where it is declared, and the module is always
    /// followed by a `.`: a callee that has the module's name as a word
    /// of its own (`A.proj<A where A: A.HasPair>(A) -> A.Pair`) has both
    /// readings, and is not one.
    static func isNominalResult(_ type: String, of callee: String) -> Bool {
        guard let dot = callee.firstIndex(of: ".") else { return false }
        let module = callee[..<dot]
        let words = callee.split { !($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") }
        guard !words.contains(where: { $0 == module }) else { return false }
        return !containsGenericParameterToken(type.replacingOccurrences(of: "\(module).", with: "m."))
    }

    /// The register of a struct result whose whole value is one scalar
    /// field: `struct D { var d: Double }` comes back in v0 and `struct U
    /// { var u: UInt64 }` in x0 (GenCall.cpp, the native result schema
    /// enumerates the one component), and the register is that field of
    /// the result, never a scalar the callee returns. Only a struct of
    /// this image with a non-generic layout whose one field covers its
    /// bytes, down a path of such wrappers, to an 8-byte integer or a
    /// float. A narrower integer leaves the rest of x0 undefined. Nil for
    /// anything else.
    static func oneFieldResultBank(
        _ type: String, fieldMaps: [String: FieldMap], enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex
    ) -> ValueTracer.CallResultBank? {
        guard let map = fieldMaps[type], map.isStruct == true, map.isGeneric == false, !map.mayBeResilient,
              let leaf = SwiftLowering.scalarFieldLeaf(
                in: map, offset: 0, bytes: map.instanceSize, fieldMaps: fieldMaps,
                enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex)
        else { return nil }
        let path = leaf.path.joined(separator: ".")
        switch SwiftLowering.of(leaf.type, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
        case .oneInteger where map.instanceSize == 8: return .integerField(path: path)
        case .oneFloat:
            return scalarFloatingWidth(leaf.type).map { .floatingField(path: path, bits: $0) }
        default: return nil
        }
    }

    /// The wrapped type of `Swift.Optional<T>`, `T?` or `T!`, or nil.
    static func optionalPayload(_ type: String) -> String? {
        if type.hasPrefix("Swift.Optional<"), type.hasSuffix(">") {
            return String(type.dropFirst("Swift.Optional<".count).dropLast())
        }
        if type.hasSuffix("?") || type.hasSuffix("!") { return String(type.dropLast()) }
        return nil
    }

    /// Whether the function reads the x8 it was called with on some path before
    /// writing it (`IndirectResultUse.reads`, a CFG walk over Capstone's operand
    /// roles). Under the Swift and AAPCS64 conventions an incoming x8 is only
    /// ever the indirect-result buffer, so a read means the result goes to
    /// memory, not x0/v0.
    static func readsIncomingIndirectResult(_ function: DisassembledFunction, cfg: FunctionCFG? = nil) -> Bool {
        let use = cfg.map { indirectResultUse(of: function, cfg: $0) } ?? indirectResultUse(of: function)
        return use == .reads
    }

    /// A specialization's name without its leading `function signature
    /// specialization <…> of ` and `generic specialization <…> of ` clauses:
    /// the function it specializes, as its name prints it. Any other name is
    /// returned unchanged.
    /// An accessor's name with its property, or with `(unknown)` in its
    /// place. A stripped binary's metadata names a vtable accessor by its
    /// kind alone, `Sample.Widget.setter`, and read as `Owner.property.setter`
    /// its type became the property: `self.Widget = 0` for the `label`
    /// setter. `owner` is the type the accessor belongs to, as its simple or
    /// qualified name.
    static func namingItsProperty(_ name: String, ownedBy owner: String) -> String {
        let accessors = ["getter", "setter", "modify", "read"]
        let head = name.range(of: " : ").map { String(name[..<$0.lowerBound]) } ?? name
        guard let dot = head.lastIndex(of: "."), accessors.contains(String(head[head.index(after: dot)...]))
        else { return name }
        let base = head[..<dot]
        guard base == owner || base.hasSuffix("." + owner) || owner.hasSuffix("." + base) else { return name }
        return String(base) + ".(unknown)" + name[dot...]
    }

    /// For a method of a frozen standard-library struct (or a type nested in
    /// one), whether it is static; nil for anything else. A protocol
    /// requirement (`Swift.Collection.endIndex.getter`) is not one: it takes
    /// an address-only `self` in x20. Nor is a stdlib class
    /// (`Swift._DictionaryStorage`), whose `self` is its reference in x20.
    static func standardLibraryStructMethod(_ callee: String) -> Bool? {
        var name = Substring(withoutSpecializationClauses(callee))
        let isStatic = name.hasPrefix("static ")
        if isStatic { name = name.dropFirst("static ".count) }
        guard name.hasPrefix("Swift.") else { return nil }
        let root = name.dropFirst("Swift.".count).prefix { $0.isLetter || $0.isNumber || $0 == "_" }
        // A method has a member after its type: `Swift.String.append`.
        guard name.dropFirst("Swift.".count + root.count).hasPrefix("."),
              standardLibraryStructs.contains(String(root))
        else { return nil }
        // A mutating method's x20 is `self`'s address whatever the caller
        // computed it from: an accessor that writes, or a method the
        // standard library declares `mutating`.
        let head = name.prefix { $0 != "(" && $0 != " " }
        if head.hasSuffix(".setter") || head.hasSuffix(".modify") || head.hasSuffix(".unsafeMutableAddressor")
            || standardLibraryMutatingMembers.contains(String(head.split(separator: ".").last ?? "")) {
            return nil
        }
        // An initializer takes its thin metatype, as a static method does:
        // `Dictionary.init(self: r0, …)` named a value left in x20.
        return isStatic || head.hasSuffix(".init")
    }

    /// For a member of a struct or an enum a system module declares
    /// `@frozen` (`SDKFrozenTypes`), whether it is static (an initializer
    /// too); nil for anything else. Swift passes a frozen type's `self` in
    /// x20 only by address, when it is address-only or the member is
    /// mutating; a loadable one travels as its words after the formals
    /// (`One<T>.get()` is `(i64 self, ptr T)`). A resilient one's always
    /// travels by address in x20: `Date.timeIntervalSince1970` is `(ptr
    /// swiftself)`, and its caller may forward an address it was handed.
    static func systemValueTypeMember(_ callee: String) -> Bool? {
        var name = Substring(withoutSpecializationClauses(callee))
        let isStatic = name.hasPrefix("static ")
        if isStatic { name = name.dropFirst("static ".count) }
        while name.hasPrefix("(extension in "), let colon = name.firstIndex(of: ":") {
            name = name[name.index(after: colon)...]
        }
        // `Swift.Array< where A: Swift.Equatable>.f`: the constrained
        // extension's clause is no part of the type's name.
        var head = ""
        var depth = 0
        for character in name {
            if depth == 0, character == "(" || character == " " { break }
            if character == "<" { depth += 1 } else if character == ">", depth > 0 { depth -= 1 } else if depth == 0 {
                head.append(character)
            }
        }
        let parts = head.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 3 else { return nil }
        for length in stride(from: parts.count - 1, through: 2, by: -1) {
            let owner = parts.prefix(length).joined(separator: ".")
            if let mutating = SDKFrozenTypes.mutatingMembers[owner] {
                // A mutating member (an accessor that writes, or a method
                // the interface declares `mutating`) takes `self`'s address
                // in x20: `Hasher._combine(self: arg0, 0)` is the caller's
                // `inout Hasher`.
                let member = parts[length...]
                guard let first = member.first, !mutating.contains(String(first)),
                      !["setter", "modify", "unsafeMutableAddressor"].contains(String(member.last ?? ""))
                else { return nil }
                return isStatic || first == "init"
            }
            // A resilient value type or a class: x20 may be `self`.
            if SDKMetadataAccessors.types[owner] != nil { return nil }
        }
        return nil
    }

    /// Members the standard library's frozen structs declare `mutating`
    /// (String.swift, StringRangeReplaceableCollection.swift, Array.swift,
    /// Dictionary.swift, Set.swift).
    static let standardLibraryMutatingMembers: Set<String> = [
        "append", "insert", "remove", "removeAll", "removeLast", "removeFirst", "removeSubrange",
        "replaceSubrange", "reserveCapacity", "updateValue", "removeValue", "popLast", "popFirst",
        "_appendElementAssumeUniqueAndCapacity", "_makeUniqueAndReserveCapacityIfNotUnique",
        "_reserveCapacityAssumingUniqueBuffer", "_appendElement", "_makeMutableAndUnique",
    ]

    /// Frozen value types of the standard library whose methods' `self`
    /// travels by value (stdlib/public/core, `@frozen public struct`), each
    /// at most four words. Not Hasher: larger than four words, every one of
    /// its methods takes `self` by address in x20.
    static let standardLibraryStructs: Set<String> = [
        "String", "Substring", "Character", "StaticString", "Array", "ArraySlice", "ContiguousArray",
        "Dictionary", "Set", "Optional", "Range", "ClosedRange", "Int", "Int8", "Int16", "Int32", "Int64",
        "UInt", "UInt8", "UInt16", "UInt32", "UInt64", "Double", "Float", "Float16", "Bool",
        "UnsafePointer", "UnsafeMutablePointer", "UnsafeRawPointer", "UnsafeMutableRawPointer",
        "UnsafeBufferPointer", "UnsafeMutableBufferPointer", "UnsafeRawBufferPointer",
        "UnsafeMutableRawBufferPointer", "IndexingIterator", "_StringGuts", "_StringObject",
        "_NativeDictionary", "_NativeSet",
    ]

    static func withoutSpecializationClauses(_ name: String) -> String {
        var name = Substring(name)
        while name.hasPrefix("function signature specialization <") || name.hasPrefix("generic specialization <"),
              let of = name.range(of: "> of ") {
            name = name[of.upperBound...]
        }
        return String(name)
    }

    /// Whether a function signature specialization changed `self`'s
    /// parameter, which makes it thin: no swiftself, so x20 at a call to it
    /// is whatever the caller left there (`shouldModifySelfArgument`,
    /// swift/lib/SILOptimizer/FunctionSignatureTransforms). Self is the
    /// parameter after the formals, so an `Arg[n]` at or past their count
    /// names it. With an indirect result counted in, that `n` may be the
    /// last formal instead, and self is declined all the same.
    /// `<Arg[2] = Dead> of static FixIt.MultiNodeChange.makeMissing(_:_:)`
    /// read `makeMissing(self: sub_85a0(?), …)` for a value parked in x20.
    static func signatureSpecializationRewritesSelf(_ callee: String) -> Bool {
        let name = callee.hasPrefix("merged ") ? String(callee.dropFirst("merged ".count)) : callee
        guard name.hasPrefix("function signature specialization <") else { return false }
        let original = withoutSpecializationClauses(name)
        let formals = DisassembledFunction.splitSignature(original).flatMap { signature in
            DisassembledFunction.outermostArgumentListRange(of: signature.head).map {
                DisassembledFunction.splitTopLevelArguments(signature.head[$0]).count
            }
        } ?? 0
        let clauses = name.dropLast(original.count)
        return clauses.matches(of: #/Arg\[(\d+)\]/#).contains { Int($0.output.1).map { $0 >= formals } ?? true }
    }

    /// Whether a function's registers still follow the signature its name
    /// prints. A function signature specialization prints its original's
    /// signature but may change the parameters: `Arg[0] = Dead` drops one,
    /// so `<Arg[0] = Dead> of helperI(Swift.Int, Swift.Int)` takes `b` in
    /// x0 and its `b &* 23` read `return (arg0 * 23)`. Only an ownership
    /// change (`Owned To Guaranteed`, `Guaranteed To Owned`) leaves every
    /// register in place (swift/lib/Demangling/NodePrinter.cpp prints each
    /// kind; any other, a `Return =` entry or a merged specialization,
    /// declines). Every other name is its own signature.
    static func signatureSpecializationKeepsLayout(_ name: String) -> Bool {
        if name.hasPrefix("merged function signature specialization") { return false }
        let prefix = "function signature specialization <"
        guard name.hasPrefix(prefix) else { return true }
        guard let end = name.range(of: "> of ") else { return false }
        let clause = name[name.index(name.startIndex, offsetBy: prefix.count) ..< end.lowerBound]
        guard clause.wholeMatch(of: /Arg\[\d+\] = (Owned To Guaranteed|Guaranteed To Owned|Dead)(, Arg\[\d+\] = (Owned To Guaranteed|Guaranteed To Owned|Dead))*/) != nil
        else { return false }
        let rest = String(name[end.upperBound...])
        // A dead argument past the formals is `self` or a capture: nothing
        // before it moves, so each formal is where the name prints it
        // (`<Arg[1] = Dead> of Pair.none(Swift.Int)` still takes its Int in
        // x0). One among the formals shifts those after it and declines.
        let dead = clause.matches(of: /Arg\[(\d+)\] = Dead/).compactMap { Int($0.output.1) }
        if !dead.isEmpty {
            guard let formals = formalCountWhenArgumentsAreItsFormals(rest), dead.allSatisfy({ $0 >= formals })
            else { return false }
        }
        // A specialization of a specialization keeps the layout only if
        // both do: `<Arg[1] = Owned To Guaranteed> of <Arg[0] = [Closure
        // Propagated …]> of …` takes the inner one's registers.
        return signatureSpecializationKeepsLayout(rest)
    }

    /// The formals that a function signature specialization drops, by
    /// their position in the signature it prints: `<Arg[0] = Dead> of
    /// f(Swift.Int, Swift.Int)` is the clone of `f` without its first
    /// formal, so its second arrives in x0 (FunctionSignatureOpts removes
    /// the dead parameter from the clone's lowered signature). An
    /// ownership change beside it moves nothing. Nil unless the name is
    /// one specialization of an ordinary function, every clause is `Dead`
    /// or an ownership change, and its `Arg[n]` count the formals alone.
    static func deadFormals(ofSpecialization name: String) -> Set<Int>? {
        let prefix = "function signature specialization <"
        guard name.hasPrefix(prefix), let end = name.range(of: "> of ") else { return nil }
        let clause = name[name.index(name.startIndex, offsetBy: prefix.count) ..< end.lowerBound]
        let rest = String(name[end.upperBound...])
        guard clause.wholeMatch(of: /Arg\[\d+\] = (Owned To Guaranteed|Guaranteed To Owned|Dead)(, Arg\[\d+\] = (Owned To Guaranteed|Guaranteed To Owned|Dead))*/) != nil,
              withoutSpecializationClauses(rest) == rest,
              let formals = formalCountWhenArgumentsAreItsFormals(rest)
        else { return nil }
        let dead = Set(clause.matches(of: /Arg\[(\d+)\] = Dead/).compactMap { Int($0.output.1) })
        guard !dead.isEmpty, dead.allSatisfy({ $0 < formals }) else { return nil }
        return dead
    }

    /// Whether any clause of a function signature specialization, at any
    /// depth of the name, removes an argument (`Arg[n] = Dead`).
    static func signatureSpecializationDropsAnArgument(_ name: String) -> Bool {
        let original = withoutSpecializationClauses(name)
        return name.dropLast(original.count).contains(/Arg\[\d+\] = Dead/)
    }

    /// The number of formals of the function `name` prints, when a
    /// specialization's `Arg[n]` counts exactly those before anything
    /// else: a synchronous function with a result returned in registers
    /// (an `@out` result is argument 0 and shifts every index), no typed
    /// error and no tuple formal (which is one argument per element). Nil
    /// otherwise.
    static func formalCountWhenArgumentsAreItsFormals(_ name: String) -> Int? {
        let original = withoutSpecializationClauses(name)
        guard let signature = DisassembledFunction.splitSignature(original), !signature.isAsync,
              // A typed error returned indirectly is an argument as well.
              signature.thrownType == nil,
              SwiftLowering.of(signature.result).isDirect,
              let list = DisassembledFunction.outermostArgumentListRange(of: signature.head)
        else { return nil }
        let formals = DisassembledFunction.splitTopLevelArguments(signature.head[list])
        // A labeled tuple's type is not the text after its last colon.
        guard !formals.contains(where: {
            Self.tupleElements(ofParameter: $0) != nil || Self.parameterType($0).hasPrefix("(")
        }) else { return nil }
        return formals.count
    }

    /// The register→source-argument-index map to seed for a Swift free function
    /// or static method whose every parameter is a single-register scalar. In the
    /// Swift calling convention integer/pointer parameters fill x0… and
    /// floating-point ones fill v0… by independent counters, so the two are
    /// tracked separately. Nil for any signature with an aggregate, generic,
    /// `inout`, `String`, or otherwise multi-register parameter (or none), so a
    /// register is never mislabeled `arg k` when the real layout differs.
    /// The register a method of a generic struct receives its own type's
    /// metadata in, keyed as `Self`. A struct that stores a value of one
    /// of its type parameters is address-only, so `self` arrives by
    /// address in x20 whether or not the method mutates it, and IRGen adds
    /// the type's metadata as an extra source right after the formals
    /// (GenProto.cpp, the `GenericLValueMetadata` source of an indirect
    /// self): `Holder<T>.replace(_ x: T)` is `(ptr %x, ptr %"Holder<T>",
    /// ptr swiftself)`, the metadata in x1.
    ///
    /// Empty unless the struct's signature is plain parameters with no
    /// requirement (`valueGenericParameters`), one of its stored
    /// properties is exactly such a parameter, the symbol is a method of
    /// that struct with no generic signature of its own that neither
    /// throws nor is async, and each formal is a value of a type parameter
    /// (its address), an integer scalar or a float, with a general
    /// register left over.
    static func selfMetadataRegister(
        of function: DisassembledFunction, selfType: String?, vtableIndex: VTableIndex,
        enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex, fieldMaps: [String: FieldMap]
    ) -> [String: String] {
        guard let selfType, let parameters = vtableIndex.valueGenericParameters(type: selfType),
              let map = selfFieldMap(of: function, simpleName: selfType, fieldMaps: fieldMaps),
              map.fieldTypeNames.values.contains(where: { parameters.values.contains($0) }),
              isPlainMethodOfStruct(symbol: function.symbol),
              let name = function.analysisName, let signature = DisassembledFunction.splitSignature(name),
              let list = DisassembledFunction.outermostArgumentListRange(of: signature.head)
        else { return [:] }
        // The general registers of the formals: an address for a value of
        // a type parameter, one for an integer scalar, none for a float.
        var integers = 0
        for formal in DisassembledFunction.splitTopLevelArguments(signature.head[list]) {
            if parameters.values.contains(formal) { integers += 1; continue }
            switch SwiftLowering.of(formal, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
            case .oneInteger: integers += 1
            case .oneFloat: break
            default: return [:]
            }
        }
        guard integers < generalArgumentRegisterCount else { return [:] }
        return ["x\(integers)": ValueTracer.selfMetadataName]
    }

    /// Whether a symbol is a function declared in a struct itself, not an
    /// extension, with no generic signature of its own, that is neither
    /// async nor throwing.
    static func isPlainMethodOfStruct(symbol: String) -> Bool {
        var mangled = Substring(symbol)
        if mangled.hasPrefix("_$s") { mangled = mangled.dropFirst() }
        guard mangled.hasPrefix("$s"), let global = try? demangleAsNode(String(mangled)), global.kind == .global,
              global.children.count == 1, let declaration = global.children.first, declaration.kind == .function,
              declaration.children.first?.kind == .structure,
              let typeNode = declaration.children.last, typeNode.kind == .type, typeNode.children.count == 1,
              let type = typeNode.children.first, type.kind == .functionType
        else { return false }
        return type.children.allSatisfy { [.argumentTuple, .returnType].contains($0.kind) }
    }

    /// The registers an unspecialized generic free function receives its
    /// type parameters' metadata in: the integer registers right after its
    /// formals, one per parameter it passes in order, before any witness table
    /// (swift/docs/ABI/CallingConvention.rst; `pick<T>(Int, T, T) -> T` is
    /// `(sret, i64, ptr, ptr, ptr %T)`, T's metadata in x3). Empty for
    /// anything whose formals are not laid out in full, a method (its `self`
    /// and Self metadata have other places), an async function, or a
    /// signature whose passed metadata arguments are not known
    /// (`passedGenericMetadata`).
    static func genericMetadataRegisters(
        of function: DisassembledFunction, enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex,
        fieldMaps: [String: FieldMap]
    ) -> [String: String] {
        guard let name = function.analysisName, isSwiftMangled(function.symbol) else { return [:] }
        return genericMetadataRegisters(
            named: name, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, fieldMaps: fieldMaps
        ) { _ in passedGenericMetadata(symbol: function.symbol) }
    }

    /// The same for a callee known by its printed name alone, at a call:
    /// only where the signature has no requirement (`<A>`, no `where`) and
    /// every formal that mentions a type parameter is that parameter bare,
    /// so each parameter has its metadata argument, in order. A
    /// requirement can drop an argument and a formal such as `Box<A>` can
    /// supply one (`passedGenericMetadata`), which the mangled name says
    /// and the printed one does not.
    static func unconstrainedGenericMetadataRegisters(
        callee name: String, enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex,
        fieldMaps: [String: FieldMap]
    ) -> [String: String] {
        // Only the declaration's entry places these two destinations.
        guard !hasTwoLeadingTupleResultBuffers(name) else { return [:] }
        return genericMetadataRegisters(
            named: name, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, fieldMaps: fieldMaps
        ) { names in
            guard !name.contains(" where "),
                  let signature = DisassembledFunction.splitSignature(name),
                  let range = DisassembledFunction.outermostArgumentListRange(of: signature.head)
            else { return nil }
            let formals = DisassembledFunction.splitTopLevelArguments(signature.head[range]).map(parameterType)
            guard formals.allSatisfy({ names.contains($0) || !containsGenericParameterToken($0) }) else { return nil }
            return Array(names.indices)
        }
    }

    private static func genericMetadataRegisters(
        named name: String, enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex,
        fieldMaps: [String: FieldMap], passed passedParameters: ([String]) -> [Int]?
    ) -> [String: String] {
        guard signatureSpecializationKeepsLayout(name), !name.hasPrefix("function signature specialization"),
              !name.hasPrefix("generic specialization"),
              let signature = DisassembledFunction.splitSignature(name), !signature.isAsync,
              let range = DisassembledFunction.outermostArgumentListRange(of: signature.head)
        else { return [:] }
        let head = signature.head[..<range.lowerBound].dropLast()
        guard let open = head.firstIndex(of: "<"), head.hasSuffix(">"),
              head[..<open].filter({ $0 == "." }).count == 1,
              head[..<open].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." })
        else { return [:] }
        let clause = head[head.index(after: open)..<head.index(before: head.endIndex)]
        let names = (clause.range(of: " where ").map { clause[..<$0.lowerBound] } ?? clause)
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard !names.isEmpty, names.allSatisfy({ $0.wholeMatch(of: #/[A-Z][0-9]*/#) != nil }),
              let resultBuffers = leadingTupleResultBuffers(name),
              let layout = swiftCallArgumentLayout(callee: name, enumCaseIndex: enumCaseIndex,
                                                   classTypeIndex: classTypeIndex, fieldMaps: fieldMaps,
                                                   formalsOnly: true),
              layout.stack.isEmpty, let passed = passedParameters(names),
              passed.allSatisfy({ $0 < names.count })
        else { return [:] }
        let integers = layout.slots.reduce(resultBuffers) { total, slot in
            switch slot.kind {
            case .integer: total + slot.registers
            case .floating: total
            case .aggregate(let x, _): total + x
            }
        }
        var registers: [String: String] = [:]
        for (index, parameter) in passed.enumerated() where integers + index < 8 {
            registers["x\(integers + index)"] = names[parameter]
        }
        return registers
    }

    /// The type parameters a generic function's signature passes a metadata
    /// argument for, by index and in order, read from its mangled nodes.
    /// IRGen passes fewer than one each in two cases, and the arguments
    /// after a missing one move down a register: `keep<A, B>(Box<A>, B)` has
    /// B's metadata in x2, where counting parameters puts A's.
    /// - A parameter that is not canonical has no argument
    ///   (GenProto.cpp, enumerateGenericSignatureRequirements): one made
    ///   equal to another parameter or to a concrete type. One made equal
    ///   to a member type (`B == A.Item`) stays canonical.
    /// - A parameter a formal can supply is fulfilled from it
    ///   (PolymorphicConvention::considerParameter): see
    ///   `parametersFulfilled(by:)`. So is the argument of a generic
    ///   superclass bound (`A: Box<B>`), whose instance is a source by a
    ///   path this does not follow.
    /// Nil for any requirement or formal this does not know.
    static func passedGenericMetadata(symbol: String) -> [Int]? {
        var mangled = Substring(symbol)
        if mangled.hasPrefix("_$s") { mangled = mangled.dropFirst() }
        guard mangled.hasPrefix("$s"), let global = try? demangleAsNode(String(mangled)), global.kind == .global,
              global.children.count == 1, let declaration = global.children.first, declaration.kind == .function,
              let type = declaration.children.last, type.kind == .type,
              let generic = type.children.first, generic.kind == .dependentGenericType
        else { return nil }
        let parts = Array(generic.children)
        guard parts.count == 2, parts[0].kind == .dependentGenericSignature, parts[1].kind == .type,
              let function = parts[1].children.first, function.kind == .functionType,
              let arguments = function.children.first(where: { $0.kind == .argumentTuple })
        else { return nil }
        var count: Int?
        for entry in parts[0].children {
            let sides = Array(entry.children)
            switch entry.kind {
            case .dependentGenericParamCount:
                // A second count is a second depth, which a free function
                // does not have.
                guard count == nil, let parameters = entry.index else { return nil }
                count = Int(parameters)
            case .dependentGenericLayoutRequirement:
                continue
            case .dependentGenericConformanceRequirement:
                guard sides.count == 2, let constraint = sides[1].children.first,
                      constraint.kind == .protocol || constraint.kind == .class
                else { return nil }
            case .dependentGenericSameTypeRequirement:
                guard sides.count == 2, sides[1].children.first?.kind == .dependentMemberType else { return nil }
            default:
                return nil
            }
        }
        guard let count, let fulfilled = parametersFulfilled(by: arguments),
              fulfilled.allSatisfy({ $0 < count })
        else { return nil }
        return (0 ..< count).filter { !fulfilled.contains($0) }
    }

    /// The type parameters (depth 0, by index) whose metadata a formal's
    /// type node supplies, as PolymorphicConvention::considerParameter
    /// reads one. A class instance and a class's metatype are sources: the
    /// parameters among the class's generic arguments are read from its
    /// metadata, through the arguments of any struct, enum or class nested
    /// in them (FulfillmentMap::searchNominalTypeMetadata; `Box<A>`,
    /// `Box<[A]>`). The class may be a subclass of the one named, which
    /// keeps its superclass's arguments where they were. A tuple's elements
    /// are parameters of their own. An `inout` is an address, and a bare
    /// parameter, its metatype (inexact), a struct, an enum or a function
    /// supplies nothing.
    ///
    /// Nil, declining every metadata argument, for a formal that mentions a
    /// parameter in a type this does not know, a metatype of anything but a
    /// class or a bare parameter, and a class this cannot place: an
    /// Objective-C one (its generics are erased, and fulfill nothing) or
    /// one nested in another type.
    private static func parametersFulfilled(by node: Node) -> Set<Int>? {
        func mentionsParameter(_ node: Node) -> Bool {
            node.contains { $0.kind == .dependentGenericParamType }
        }
        switch node.kind {
        case .argumentTuple, .type, .tuple, .tupleElement, .owned, .shared:
            var fulfilled: Set<Int> = []
            for child in node.children {
                guard let found = parametersFulfilled(by: child) else { return nil }
                fulfilled.formUnion(found)
            }
            return fulfilled
        case .inOut, .dependentGenericParamType, .dependentMemberType, .structure, .enum,
             .boundGenericStructure, .boundGenericEnum, .functionType, .noEscapeFunctionType:
            return []
        case .boundGenericClass:
            return parametersInNominalArguments(of: node)
        case .metatype:
            guard let instance = node.children.last, instance.kind == .type, instance.children.count == 1,
                  let type = instance.children.first
            else { return nil }
            if type.kind == .dependentGenericParamType { return [] }
            if type.kind == .boundGenericClass { return parametersInNominalArguments(of: type) }
            return mentionsParameter(type) ? nil : []
        default:
            return mentionsParameter(node) ? nil : []
        }
    }

    /// The type parameters a bound generic type's metadata leads to: each
    /// argument that is a parameter, and those of an argument that is
    /// itself a bound generic type. Any other argument (a tuple, a
    /// function, a metatype, a member type) leads to none. Nil for a type
    /// that is not a Swift nominal declared at the top of its module.
    private static func parametersInNominalArguments(of node: Node) -> Set<Int>? {
        let parts = Array(node.children)
        guard parts.count == 2, parts[0].kind == .type, parts[1].kind == .typeList,
              let nominal = parts[0].children.first,
              [.class, .structure, .enum].contains(nominal.kind),
              let module = nominal.children.first, module.kind == .module,
              let moduleName = module.text, !objectiveCModuleNames.contains(moduleName)
        else { return nil }
        var fulfilled: Set<Int> = []
        for argument in parts[1].children {
            guard argument.kind == .type, argument.children.count == 1, let type = argument.children.first
            else { return nil }
            switch type.kind {
            case .dependentGenericParamType:
                let indices = Array(type.children)
                guard indices.count == 2, indices[0].index == 0, let index = indices[1].index else { return nil }
                fulfilled.insert(Int(index))
            case .boundGenericClass, .boundGenericStructure, .boundGenericEnum:
                guard let found = parametersInNominalArguments(of: type) else { return nil }
                fulfilled.formUnion(found)
            default:
                continue
            }
        }
        return fulfilled
    }

    /// The modules an imported Objective-C or C declaration is mangled in.
    private static let objectiveCModuleNames: Set<String> = ["__C", "__C_Synthesized"]

    /// The registers holding a generic free function's witness tables
    /// (register key -> index among `genericProtocolRequirements`), when
    /// their places are proven. The polymorphic arguments follow the
    /// formals: each type parameter's metadata, then one table per
    /// requirement that needs one, in signature order
    /// (swift/lib/IRGen/GenProto.cpp, enumerateGenericSignatureRequirements).
    /// Each register here assumes every protocol requirement before it took
    /// a table; whoever names a table proves that, by the protocol's
    /// in-image descriptor.
    ///
    /// Declined: a function whose metadata arguments are not all in
    /// registers, and one whose requirements `genericProtocolRequirements`
    /// declines. Also any formal that is a source of metadata for IRGen's
    /// PolymorphicConvention, which then passes less: a class instance or a
    /// metatype built from a type parameter (`Box<A>`, `Box<A>.Type`).
    /// Only a parameter's bare value, `inout` or `.Type` (an inexact
    /// metatype, no source) may mention one.
    static func genericWitnessTableRegisters(
        of function: DisassembledFunction, metadata: [String: String]
    ) -> [String: Int] {
        guard !metadata.isEmpty, let name = function.analysisName,
              let signature = DisassembledFunction.splitSignature(name),
              let range = DisassembledFunction.outermostArgumentListRange(of: signature.head)
        else { return [:] }
        let parameters = genericParameterNames(in: signature.head)
        let registers = metadata.keys.compactMap { $0.hasPrefix("x") ? Int($0.dropFirst()) : nil }
        guard parameters.count == metadata.count, registers.count == metadata.count,
              let first = registers.min(), Set(registers) == Set(first ..< first + metadata.count),
              let generic = genericProtocolRequirements(of: function), generic.parameters == parameters.count
        else { return [:] }
        let requirements = generic.requirements
        for parameter in DisassembledFunction.splitTopLevelArguments(signature.head[range]) {
            var type = Substring(parameterType(parameter))
            if type.hasPrefix("inout ") { type = type.dropFirst("inout ".count) }
            if type.hasSuffix(".Type") { type = type.dropLast(".Type".count) }
            guard parameters.contains(String(type)) || !mentionsGenericParameter(String(type), parameters)
            else { return [:] }
        }
        var tables: [String: Int] = [:]
        for index in requirements.indices {
            // The general registers in order, then the stack: a table is
            // one pointer, so past x7 each is the next eight-byte slot
            // above the entry sp (`ValueTracer.incomingStackKey`). The
            // formals and the metadata are all in registers here, so
            // nothing else is on the stack ahead of them.
            let position = first + metadata.count + index
            tables[position < generalArgumentRegisterCount
                ? "x\(position)" : ValueTracer.incomingStackKey(slot: position - generalArgumentRegisterCount)] = index
        }
        return tables
    }

    /// A generic free function's protocol requirements, in signature order:
    /// the depth-0 parameter each constrains (nil for a member type such as
    /// `A.Element`) and the protocol, printed. Read from the mangled
    /// signature, where a conformance names a protocol node and a superclass
    /// a class node, which the printed `where A: M.X` does not tell apart.
    /// A layout requirement takes no table and is skipped. Nil, declining
    /// every table, for a superclass (a metadata source), a same-type
    /// requirement (it removes a parameter), any other kind, or a signature
    /// with more than one depth.
    static func genericProtocolRequirements(
        of function: DisassembledFunction
    ) -> (parameters: Int, requirements: [(subject: String?, protocolName: String)])? {
        var mangled = Substring(function.symbol)
        if mangled.hasPrefix("_$s") { mangled = mangled.dropFirst() }
        guard mangled.hasPrefix("$s"), let global = try? demangleAsNode(String(mangled)), global.kind == .global,
              global.children.count == 1, let declaration = global.children.first, declaration.kind == .function,
              let type = declaration.children.last, type.kind == .type,
              let generic = type.children.first, generic.kind == .dependentGenericType,
              let signature = generic.children.first, signature.kind == .dependentGenericSignature
        else { return nil }
        let entries = Array(signature.children)
        guard let count = entries.first, count.kind == .dependentGenericParamCount, let parameters = count.index,
              !entries.dropFirst().contains(where: { $0.kind == .dependentGenericParamCount })
        else { return nil }
        var requirements: [(subject: String?, protocolName: String)] = []
        for entry in entries.dropFirst() {
            switch entry.kind {
            case .dependentGenericLayoutRequirement:
                continue
            case .dependentGenericConformanceRequirement:
                let parts = Array(entry.children)
                guard parts.count == 2, parts[0].kind == .type, parts[1].kind == .type,
                      let subject = parts[0].children.first, let constraint = parts[1].children.first,
                      constraint.kind == .protocol
                else { return nil }
                var name: String?
                if subject.kind == .dependentGenericParamType {
                    let indices = Array(subject.children)
                    guard indices.count == 2, indices[0].index == 0, let index = indices[1].index,
                          index < parameters, index < 26, let scalar = Unicode.Scalar(65 + Int(index))
                    else { return nil }
                    name = String(Character(scalar))
                } else if subject.kind != .dependentMemberType {
                    return nil
                }
                requirements.append((name, constraint.print(using: .default)))
            default:
                return nil
            }
        }
        return (Int(parameters), requirements)
    }

    static func swiftScalarArgumentRegisters(
        of function: DisassembledFunction, enumCaseIndex: EnumCaseIndex = EnumCaseIndex(),
        classTypeIndex: ClassTypeIndex = ClassTypeIndex(), fieldMaps: [String: FieldMap] = [:],
        isOpaqueExistential: (String) -> Bool = { _ in false },
        isClassBoundExistential: (String) -> Bool = { _ in false }
    ) -> [String: Int]? {
        swiftArgumentRegisters(of: function, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex,
                               fieldMaps: fieldMaps, isOpaqueExistential: isOpaqueExistential,
                               isClassBoundExistential: isClassBoundExistential)?.scalars
    }

    /// `swiftScalarArgumentRegisters`, with the register that holds each
    /// class-bound existential parameter's witness table (register key ->
    /// parameter index); the parameter itself is the object, in the register
    /// before it.
    /// For async declarations this is the no-isolation-prefix candidate;
    /// asyncEntryParameterConvention retains only bank-independent facts.
    /// The integers that are one whole eight-byte word.
    static let wordSizedIntegers: Set<String> = ["Swift.Int", "Swift.UInt", "Swift.Int64", "Swift.UInt64"]
    /// The scalars that take one whole eight-byte word on the stack.
    static let wordSizedStackScalars: Set<String> = wordSizedIntegers.union(["Swift.Double"])

    /// Whether a call binds its callee's result to a word-sized integer:
    /// the result is one of the callee's own type parameters (`copy<A>(A)
    /// -> A`) and the register that carries that parameter's metadata
    /// holds a load of `type metadata for Swift.Int` (or another of
    /// `wordSizedIntegers`) at the call. The callee writes that integer
    /// through x8, so the caller's buffer is one word, and the call's
    /// value.
    ///
    /// False where the metadata register is not proven
    /// (`unconstrainedGenericMetadataRegisters`), or holds anything else:
    /// another type's metadata, the caller's own type parameter, an
    /// accessor's result, the bare address of this image's own metadata
    /// (`add x1, x9, #0x10` past `…Mf`), which has no name here yet.
    static func bindsGenericResultToAWord(
        callee: String, arguments: [AbstractValue], resolver: ReferenceResolver,
        enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex, fieldMaps: [String: FieldMap]
    ) -> Bool {
        guard let result = swiftReturnTypeName(ofDemangled: callee) else { return false }
        let registers = unconstrainedGenericMetadataRegisters(
            callee: callee, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, fieldMaps: fieldMaps)
        guard let register = registers.first(where: { $0.value == result })?.key,
              let index = Int(register.dropFirst()), index < arguments.count,
              case .loaded(let slot) = arguments[index], let name = resolver.loadedName(at: slot)
        else { return false }
        return wordSizedIntegers.contains { name == "type metadata for \($0)" }
    }


    static func swiftArgumentRegisters(
        of function: DisassembledFunction, enumCaseIndex: EnumCaseIndex = EnumCaseIndex(),
        classTypeIndex: ClassTypeIndex = ClassTypeIndex(), fieldMaps: [String: FieldMap] = [:],
        isOpaqueExistential: (String) -> Bool = { _ in false },
        isClassBoundExistential: (String) -> Bool = { _ in false },
        keepingProvenPrefix: Bool = false
    ) -> (scalars: [String: Int], existentialTables: [String: Int],
          fields: [String: (argument: Int, offset: Int)], fieldMaps: [Int: FieldMap])? {
        guard function.objcMethod == nil, let name = function.layoutName,
              Self.isSwiftMangled(function.symbol),
              // `default argument 1 of print(_:separator:terminator:)` is a
              // generator with no parameters of its own (the compiler's
              // lowering: `define … @"…fA0_"()`); the list in its name is
              // the function's it supplies a default for.
              !name.hasPrefix("default argument "),
              // A specialization that only drops unused formals keeps the
              // others in order, each in the next register.
              let deadFormals = Self.signatureSpecializationKeepsLayout(name)
                  ? Set<Int>() : Self.deadFormals(ofSpecialization: name),
              // A getter/setter/accessor or a name without a call signature has no
              // ordinary parameter list to seed.
              let split = DisassembledFunction.splitSignature(name),
              // An async function with an indirect result takes the buffer
              // first, in x0 (`@bigRes(ptr %0, ptr swiftasync %1, i64 %2)`):
              // seeded from the printed signature, `arg0` named the buffer
              // and `x` read as raw x1. A result not proven direct may be
              // indirect, so nothing is seeded.
              !split.isAsync || SwiftLowering.of(split.result, enumCaseIndex: enumCaseIndex,
                                                 classTypeIndex: classTypeIndex).isDirect
        else { return nil }
        let signature = split.head
        // A tuple result with a generic element takes its buffers first,
        // from x0 (`dup<A>(A) -> (A, A)` receives its A in x2).
        guard let resultBuffers = Self.leadingTupleResultBuffers(name),
              resultBuffers < 2 || (function.source == .symbol && function.analysisName == name),
              let paramsRange = DisassembledFunction.outermostArgumentListRange(of: signature)
        else { return nil }
        let parameters = DisassembledFunction.splitTopLevelArguments(signature[paramsRange])
        guard !parameters.isEmpty else { return nil }

        var registers: [String: Int] = [:], tables: [String: Int] = [:]
        var fields: [String: (argument: Int, offset: Int)] = [:], argumentMaps: [Int: FieldMap] = [:]
        var integerIndex = resultBuffers, floatIndex = 0
        // A scalar that no longer fits its register bank goes on the
        // stack, and the two banks fill independently
        // (swift/docs/ABI/CallingConventionSummary.rst): nine Ints and
        // then a Double has the Double in v0. The scalar on the stack is
        // not seeded, and scalars after it take the next register of
        // their own bank.
        var spilled = false
        // Where the next stack argument begins, in bytes above the entry
        // sp, while every one so far is a whole word: arguments on the
        // stack are packed by their own size (`…Summary.rst`, "the
        // stack"), so past one of another size the offset is not read.
        var stackOffset: Int? = 0
        /// Places a scalar that went to the stack: seeded where it is a
        /// word-sized integer at a known offset, counted where it is a
        /// Double, and otherwise the end of what is known.
        func spill(_ parameter: String, index: Int) {
            spilled = true
            let type = Self.parameterType(parameter)
            guard let offset = stackOffset, Self.wordSizedStackScalars.contains(type) else {
                stackOffset = nil
                return
            }
            if type != "Swift.Double" { registers["stack@\(offset)"] = index }
            stackOffset = offset + 8
        }
        // Any other formal that no longer fits places nothing after it
        // here. The formals before it are where they were found: a
        // register is assigned from the parameters ahead of it alone.
        // With nine integers the first eight are still x0 to x7.
        func provenPrefix() -> (scalars: [String: Int], existentialTables: [String: Int],
                                fields: [String: (argument: Int, offset: Int)], fieldMaps: [Int: FieldMap])? {
            guard keepingProvenPrefix, !registers.isEmpty else { return nil }
            return (registers, tables, fields, argumentMaps)
        }
        for (index, parameter) in parameters.enumerated() {
            // The clone has no register for a dead formal, whatever its
            // type: the whole argument is gone from the lowered signature.
            if deadFormals.contains(index) { continue }
            switch Self.scalarParameterClass(parameter, enumCaseIndex: enumCaseIndex,
                                             classTypeIndex: classTypeIndex) {
            case .integer:
                guard integerIndex < 8 else {
                    guard keepingProvenPrefix else { return nil }
                    spill(parameter, index: index)
                    continue
                }
                registers["x\(integerIndex)"] = index
                integerIndex += 1
            case .floating:
                guard floatIndex < 8 else {
                    guard keepingProvenPrefix else { return nil }
                    spill(parameter, index: index)
                    continue
                }
                registers["v\(floatIndex)"] = index
                floatIndex += 1
            case .aggregate?:
                // `scalarParameterClass` classifies scalars only.
                return nil
            case nil:
                // Past a scalar that went to the stack, only a scalar is
                // placed: how a composite splits across a full bank is not
                // read here.
                // A tuple formal is expanded: each element is its own lowered
                // argument, in order, in the next register of its bank
                // (SILFunctionType.cpp, the tuple case of the formal
                // parameter visitor). `pairThen(_ p: (a: Int, b: Int), _ k:
                // Int)` has p.a in x0, p.b in x1 and k in x2.
                if let elements = Self.tupleElements(ofParameter: parameter) {
                    let integers = elements.count(where: { Self.wordSizedIntegers.contains($0.type) })
                    let doubles = elements.count(where: { $0.type == "Swift.Double" })
                    // An element of any other type (a String, a nested
                    // tuple, a closure) has a footprint this does not read.
                    guard integers + doubles == elements.count,
                          integerIndex + integers <= Self.generalArgumentRegisterCount,
                          floatIndex + doubles <= Self.generalArgumentRegisterCount
                    else { return provenPrefix() }
                    for (position, element) in elements.enumerated() {
                        if element.type == "Swift.Double" {
                            fields["v\(floatIndex)"] = (index, position * 8)
                            floatIndex += 1
                        } else {
                            fields["x\(integerIndex)"] = (index, position * 8)
                            integerIndex += 1
                        }
                    }
                    argumentMaps[index] = FieldMap(
                        typeName: parameter, instanceSize: elements.count * 8,
                        fields: elements.enumerated().map { (offset: $0.offset * 8, bytes: 8, name: $0.element.label, typeEncoding: "") })
                    continue
                }
                let type = Self.parameterType(parameter)
                if Self.wideIntegerParameterTypes.contains(type) {
                    // Limit this to ordinary synchronous Swift free function entries.
                    let declaration = signature[..<paramsRange.lowerBound].dropLast()
                    guard keepingProvenPrefix, function.source == .symbol, function.analysisName == name, !split.isAsync, !split.isThrowing,
                          declaration.wholeMatch(of: #/[A-Za-z_][A-Za-z0-9_]*\.[A-Za-z_][A-Za-z0-9_]*/#) != nil
                    else { return provenPrefix() }
                    // Darwin PCS does not align the register pair to an even index.
                    // If only x7 remains, both halves go to the stack and x7 is reserved.
                    if integerIndex + Self.wideIntegerRegisterWords <= Self.generalArgumentRegisterCount {
                        integerIndex += Self.wideIntegerRegisterWords
                    } else {
                        guard let offset = stackOffset else { return provenPrefix() }
                        let alignment = Self.wideIntegerStackAlignment
                        let start = (offset + alignment - 1) / alignment * alignment
                        stackOffset = start + Self.wideIntegerStackAlignment
                        integerIndex = Self.generalArgumentRegisterCount
                    }
                    continue
                }
                // A String is two lowered words, placed one at a time: with
                // one integer register left its first word is x7 and its
                // second the first stack word, and with none both are on
                // the stack, after whatever is there already: past a ninth
                // Double at [sp] the second word is [sp, #8]. Neither word
                // is the parameter, and the formals after it are found
                // past its words.
                if keepingProvenPrefix, split.thrownType == nil, Self.twoWordStringTypes.contains(type),
                   let offset = stackOffset, integerIndex >= 7 {
                    stackOffset = offset + 8 * (integerIndex - 6)
                    integerIndex = 8
                    continue
                }
                if spilled { return provenPrefix() }
                // A footprint the ABI fixes (a String's two words, an
                // Optional scalar's payload and tag, a StaticString's three
                // words) is left unseeded, since no one register is the
                // parameter, but the parameters after it
                // still have proven registers: `afterString(_:_:)`'s Int is
                // x2. Anything else is not provably laid out: seed nothing.
                // A one-case enum is zero-sized: it takes no register. A
                // resilient one is still passed by address.
                if enumCaseIndex.isSingleCaseEnum(type), !enumCaseIndex.isResilient(type) { continue }
                // A value of a generic parameter (`A`, `A.Element`) arrives as
                // its address, one integer register (as `swiftCallArgumentLayout`
                // lays it out), and that address is the parameter.
                if Self.isGenericValue(type, Self.genericParameterNames(in: split.head)) {
                    guard integerIndex < 8 else { return provenPrefix() }
                    registers["x\(integerIndex)"] = index
                    integerIndex += 1
                    continue
                }
                // An opaque existential of a protocol this image declares
                // (`_ s: any Shape`, printed `Module.Shape`) is a five-word
                // container passed by address: one integer register, which
                // is the parameter.
                if isOpaqueExistential(type) {
                    guard integerIndex < 8 else { return provenPrefix() }
                    registers["x\(integerIndex)"] = index
                    integerIndex += 1
                    continue
                }
                // A class-bound existential (`_ n: any Named`, `Named:
                // AnyObject`) is the object and then its one witness table,
                // two integer registers.
                if isClassBoundExistential(type) {
                    guard integerIndex + 2 <= 8 else { return provenPrefix() }
                    registers["x\(integerIndex)"] = index
                    tables["x\(integerIndex + 1)"] = index
                    integerIndex += 2
                    continue
                }
                // A struct this image lays out takes its fields' registers
                // (`SwiftLowering.aggregateRegisters`): no one of them is the
                // parameter, but those after it are placed. Declined,
                // `callPut(_ b: Box, _ k: Int)` seeded nothing, `k` included.
                if let banks = SwiftLowering.aggregateRegisters(
                    of: type, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
                    guard integerIndex + banks.integers <= 8, floatIndex + banks.floats <= 8 else { return provenPrefix() }
                    // A struct of scalars passed in registers: each field is
                    // the next register of its own bank, so each register is
                    // `arg<n>.field` (`borrowFD(_ fd: FileDesc)` reads fd.fd
                    // in w0).
                    // Any other struct passed directly goes by the ordered
                    // registers its scalars lower to: `read(_ v: H)` with
                    // `H { h: Float16 }` has v.h in h0. A register that is
                    // not exactly one scalar field takes its place and
                    // names nothing.
                    if let map = Self.namedFieldMap(type, in: fieldMaps),
                       let layout = map.mixedScalarFieldBanksInRegisters.map({ $0.map { (offset: Optional($0.offset), isFloat: $0.isFloat) } })
                        ?? SwiftLowering.directReceiverRegisters(
                            of: map, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
                        var (integer, float) = (integerIndex, floatIndex)
                        for field in layout {
                            if field.isFloat { fields["v\(float)"] = field.offset.map { (index, $0) }; float += 1 }
                            else { fields["x\(integer)"] = field.offset.map { (index, $0) }; integer += 1 }
                        }
                        argumentMaps[index] = map
                    }
                    // A struct too large for registers is passed by address,
                    // one integer register, and that address is the parameter
                    // (`bigField(_ big: Big, _ k: Int)` loads big.c from
                    // [x0, #0x10]), as a generic value's is.
                    if SwiftLowering.directAggregateRegisters(
                        of: type, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) == nil,
                       banks == (1, 0) {
                        registers["x\(integerIndex)"] = index
                    }
                    integerIndex += banks.integers
                    floatIndex += banks.floats
                    continue
                }
                guard split.thrownType == nil,
                      let words = Self.integerRegisterFootprint(ofParameterType: type),
                      integerIndex + words <= 8
                else {
                    // A parameter of no proven footprint places nothing
                    // after it. Those before it are where they were found:
                    // a register is assigned from the parameters ahead of
                    // it alone. For an entry that is worth keeping; a list
                    // that must be whole (a call's layout) is none.
                    guard keepingProvenPrefix, !registers.isEmpty else { return nil }
                    return (registers, tables, fields, argumentMaps)
                }
                // An `inout` parameter is its address, one register, as a
                // call site lays it out: `mix(_ h: inout Hasher, …)` passes
                // that `h` to `h.combine(v)` as `self` in x20.
                if type.hasPrefix("inout ") { registers["x\(integerIndex)"] = index }
                integerIndex += words
            }
        }
        return (registers, tables, fields, argumentMaps)
    }

    /// The register class of each source parameter of a Swift callee, in order,
    /// from its demangled name, or nil when that layout is not proven.
    ///
    /// A call site snapshots x0–x7 positionally, so a register the callee never
    /// reads renders as an argument (`one(arg0, arg1)` for `one(_: Int)`), and an
    /// integer after a Double reads in the Double's position. Laying the
    /// arguments out from the signature fixes both, but only where the footprint
    /// of every parameter is proven: integer-class and float-class scalars of
    /// one register each, on independent counters (`scalarParameterClass`),
    /// plus the String and `inout` footprints of `swiftCallArgumentSlots`.
    /// Declined: a parameter of any other type (an aggregate takes several
    /// registers, a generic or resilient one is indirect), a generic or
    /// specialized or closure or thunk name (trailing metadata and witness
    /// tables, other conventions), `async` (the context and continuation), and
    /// an instance method whose `self` may be a value type, which travels after
    /// the formals. A class method's `self` is in x20, an initializer's or a
    /// static method's metatype is in x20 or nowhere, so their formals start at
    /// x0 and are accepted.
    static func swiftCallArgumentLayout(
        callee: String, enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex
    ) -> [ScalarParameterClass]? {
        swiftCallArgumentSlots(callee: callee, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex)?
            .map(\.kind)
    }

    /// `swiftCallArgumentLayout` with each parameter's demangled type, which
    /// renders a constant in that slot (`2.5` for a Double, `true` for a Bool).
    /// `Module.(tick in _0A1B2C)` as `Module.tick`: a private declaration's
    /// discriminator is not part of how it is called.
    static func withoutPrivateDiscriminators(_ name: String) -> String {
        guard name.contains(" in _") else { return name }
        return name.replacingOccurrences(of: #"\(([A-Za-z_][A-Za-z0-9_]*) in _[0-9A-F]+\)"#,
                                         with: "$1", options: .regularExpression)
    }

    /// Whether `callee` is an instance property getter of `Swift.String`
    /// (`Swift.String.utf8.getter : Swift.String.UTF8View`), which takes
    /// exactly the String's two words and nothing else. Its `get` is
    /// nonmutating, so the words travel as the trailing formal, in x0, x1.
    static func isStringInstanceGetter(_ callee: String) -> Bool {
        guard callee.hasPrefix("Swift.String."), let colon = callee.range(of: ".getter : ") else { return false }
        let property = callee[callee.index(callee.startIndex, offsetBy: "Swift.String.".count) ..< colon.lowerBound]
        // A subscript's getter takes its index too.
        return !property.isEmpty && property != "subscript"
            && property.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    /// `name` without a generic parameter clause it ends in: `M.f<A where A:
    /// M.P>` is `M.f`, and `M.Box<A>.get` is itself. The clause is matched
    /// from its closing bracket; the `>` of an arrow inside it closes
    /// nothing. An unbalanced name is returned as it is.
    static func withoutTrailingGenericClause(_ name: Substring) -> Substring {
        guard name.last == ">" else { return name }
        var depth = 0
        var index = name.endIndex
        while index > name.startIndex {
            index = name.index(before: index)
            switch name[index] {
            case ">" where index > name.startIndex && name[name.index(before: index)] == "-": break
            case ">": depth += 1
            case "<":
                depth -= 1
                if depth == 0 { return name[..<index] }
            default: break
            }
        }
        return name
    }

    /// The general registers the `self` of a value type another module
    /// extends takes after the member's formals, when its name alone proves
    /// it: one for a frozen fixed-width integer. Any other receiver is two
    /// words or more, or of a layout its name does not give, and has none
    /// here. (Another module cannot extend a type of this image, so no
    /// layout read from this image applies.)
    static func extensionReceiverWords(_ receiver: String) -> Int? {
        SwiftLowering.fixedWidthIntegers.contains(receiver) ? 1 : nil
    }

    /// Whether a callee reached with `self` in x20 takes, in the registers
    /// from x0, its printed formals and then only hidden generic words: a
    /// member an extension adds, or a protocol witness thunk. Not a
    /// specialization, whose body may take fewer or other parameters than
    /// its name prints, nor any member a signature layout already places.
    static func takesOnlyFormalsBesideContextSelf(_ callee: String) -> Bool {
        callee.hasPrefix("(extension in ") || callee.hasPrefix("protocol witness for ")
    }

    /// Whether a property getter takes nothing in x0–x7: a static property's
    /// (the metatype rides in x20), a class instance property's (self in
    /// x20) or a global's. A value type's instance getter does not qualify,
    /// since a small struct's `self` travels in x0 onward. Subscripts take
    /// their index. Generic metadata, which a getter may also receive, is
    /// plumbing the renderer hides anyway.
    static func getterTakesNoArguments(_ callee: String, classTypeIndex: ClassTypeIndex) -> Bool {
        // A dispatch thunk's getter takes `self` in x20; x0 and x1 hold a
        // requirement's Self metadata and witness table, which printed as
        // two arguments: `Actor.unownedExecutor.getter(type metadata
        // accessor for Swift.MainActor(0), …)`.
        let isDispatchThunk = callee.hasPrefix(dispatchThunkPrefix)
        // A specialization of a qualifying getter only drops or re-owns
        // parameters (`<Arg[0] = Dead>` is the unused metatype).
        var name = isDispatchThunk ? String(callee.dropFirst(dispatchThunkPrefix.count)) : callee
        for prefix in ["function signature specialization <", "generic specialization <"] where name.hasPrefix(prefix) {
            guard let of = name.range(of: "> of ") else { return false }
            name = String(name[of.upperBound...])
        }
        guard let colon = name.range(of: " : ") else { return false }
        var base = withoutPrivateDiscriminators(String(name[..<colon.lowerBound]))
        guard base.hasSuffix(".getter") else { return false }
        base.removeLast(".getter".count)
        let isStatic = base.hasPrefix("static ")
        if isStatic { base.removeFirst("static ".count) }
        // A subscript's getter takes its index: `Grid.subscript.getter :
        // (Swift.Int) -> Swift.Int` read `subscript.getter(self: arg0)`
        // for `g[i]`.
        guard !base.isEmpty, base.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }),
              let dot = base.lastIndex(of: "."), !base[base.index(after: dot)...].isEmpty,
              base[base.index(after: dot)...] != "subscript"
        else { return false }
        let context = String(base[..<dot])
        return isDispatchThunk || isStatic || !context.contains(".") || classTypeIndex.isClass(context)
    }

    /// A setter as the function it is, for `swiftCallArgumentLayout`: a
    /// class instance property's, a static one's or a global's takes the new
    /// value from x0 (`self` or the metatype rides in x20), so `M.C.x.setter
    /// : Swift.Int` is `M.C.setter(Swift.Int) -> ()`. Its name prints no
    /// parameter list, so its arity came from its body, and a filtered run
    /// has no body for a callee it reached through a vtable: `self.x.setter()`
    /// and `self.s.setter(?, <the br x1 target>)` beside the whole image's
    /// `(?)`. Nil for anything else: a value type's non-mutating setter
    /// takes `self` after the value, and a subscript's takes its index.
    static func setterLayoutName(_ callee: String, classTypeIndex: ClassTypeIndex) -> String? {
        guard let colon = callee.range(of: " : ") else { return nil }
        var base = withoutPrivateDiscriminators(String(callee[..<colon.lowerBound]))
        guard base.hasSuffix(".setter") else { return nil }
        base.removeLast(".setter".count)
        let isStatic = base.hasPrefix("static ")
        if isStatic { base.removeFirst("static ".count) }
        guard !base.isEmpty, base.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }),
              let dot = base.lastIndex(of: "."), !base[base.index(after: dot)...].isEmpty,
              base[base.index(after: dot)...] != "subscript"
        else { return nil }
        let context = String(base[..<dot])
        guard isStatic || !context.contains(".") || classTypeIndex.isClass(context) else { return nil }
        return "\(isStatic ? "static " : "")\(context).setter(\(callee[colon.upperBound...])) -> ()"
    }

    /// An ordinary property's setter has one logical assigned value even
    /// when its value-type receiver or value cannot be placed in registers.
    /// This contract supplies no machine layout: a function-valued property
    /// is still one value, and a subscript or thunk is not an ordinary setter.
    static func ordinarySetterAssignedValueType(_ callee: String) -> String? {
        guard let marker = callee.range(of: ".setter : ") else { return nil }
        var base = withoutPrivateDiscriminators(String(callee[..<marker.lowerBound]))
        if base.hasPrefix("static ") { base.removeFirst("static ".count) }
        guard !base.isEmpty,
              base.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }),
              base.split(separator: ".", omittingEmptySubsequences: false).allSatisfy({ !$0.isEmpty }),
              let dot = base.lastIndex(of: ".")
        else { return nil }
        let property = base[base.index(after: dot)...]
        guard property != "subscript", property != "init", property != "deinit" else { return nil }
        let type = callee[marker.upperBound...].trimmingCharacters(in: .whitespaces)
        return type.isEmpty ? nil : type
    }

    static let dispatchThunkPrefix = "dispatch thunk of "


    /// Each source parameter's register bank, how many registers of it the
    /// parameter takes, and its demangled type. A scalar takes one; so does an
    /// `inout` parameter of any type, which is passed as its address. A
    /// `String` takes two integer registers (count and flags, then the object),
    /// and so does a `String?`, whose nil is an extra inhabitant
    /// (`takeOptString(nil, 7)` passes 0 in x0 and x1, 7 in x2). Any other
    /// parameter declines the whole layout, and so does a typed throw, whose
    /// error may travel through an extra pointer parameter.
    /// `anyContext` accepts a member of any type, a value type's included,
    /// whose `self` may follow the formal parameters: the slots are then
    /// only the leading ones.
    static func swiftCallArgumentSlots(
        callee: String, enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex,
        anyContext: Bool = false
    ) -> [(kind: ScalarParameterClass, registers: Int, type: String)]? {
        swiftCallArgumentLayout(callee: callee, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex,
                                anyContext: anyContext)
            .flatMap { $0.stack.isEmpty ? $0.slots : nil }
    }

    /// Whether a generic function's printed result is a tuple with a generic
    /// element, whose buffers come before the formals from x0.
    static func returnsGenericTupleFromX0(_ callee: String) -> Bool {
        guard let signature = DisassembledFunction.splitSignature(callee),
              let range = DisassembledFunction.outermostArgumentListRange(of: signature.head)
        else { return false }
        let name = signature.head[..<range.lowerBound].dropLast()
        guard let open = name.firstIndex(of: "<"), name.hasSuffix(">") else { return false }
        let clause = name[name.index(after: open)..<name.index(before: name.endIndex)]
        let names = (clause.range(of: " where ").map { clause[..<$0.lowerBound] } ?? clause)
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard names.allSatisfy({ $0.wholeMatch(of: #/[A-Z][0-9]*/#) != nil }) else { return false }
        let result = signature.result.trimmingCharacters(in: .whitespaces)
        return result.hasPrefix("(") && !result.hasPrefix("()") && mentionsGenericParameter(result, Set(names))
    }

    /// The count of leading result buffers, not including any result in x8.
    /// A supported pair has one buffer beside a direct integer, or two
    /// buffers with no direct result. An unsupported generic tuple is nil.
    static func leadingTupleResultBuffers(_ callee: String) -> Int? {
        guard returnsGenericTupleFromX0(callee) else { return 0 }
        if hasTwoLeadingTupleResultBuffers(callee) { return 2 }
        return tupleResultBufferElement(callee) == nil ? nil : 1
    }

    /// An ordinary free function with two unconstrained type parameters,
    /// each used as one formal and one result. IRGen disables sret when
    /// there are two indirect results and appends both pointers in tuple
    /// order before the formals (GenCall.cpp, `expandIndirectResults`).
    static func hasTwoLeadingTupleResultBuffers(_ callee: String) -> Bool {
        guard let signature = DisassembledFunction.splitSignature(callee),
              !signature.isAsync, !signature.isThrowing,
              let range = DisassembledFunction.outermostArgumentListRange(of: signature.head),
              range.upperBound < signature.head.endIndex,
              signature.head.index(after: range.upperBound) == signature.head.endIndex
        else { return false }
        let head = signature.head[..<range.lowerBound].dropLast()
        guard let open = head.firstIndex(of: "<"), head.hasSuffix(">"),
              head[..<open].wholeMatch(of: #/[A-Za-z_][A-Za-z0-9_]*\.[A-Za-z_][A-Za-z0-9_]*/#) != nil
        else { return false }
        let names = head[head.index(after: open)..<head.index(before: head.endIndex)]
            .split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        let result = signature.result.trimmingCharacters(in: .whitespaces)
        guard names.count == 2, Set(names).count == names.count,
              names.allSatisfy({ $0.wholeMatch(of: #/[A-Z][0-9]*/#) != nil }),
              DisassembledFunction.splitTopLevelArguments(signature.head[range]) == names,
              result.hasPrefix("("), result.hasSuffix(")"), result.count > 2
        else { return false }
        let elements = DisassembledFunction.splitTopLevelArguments(result.dropFirst().dropLast())
        return elements == names || elements == Array(names.reversed())
    }

    /// The element of such a pair that is returned through the buffer in
    /// x0: the bare type parameter. The other comes back in x0.
    static func tupleResultBufferElement(_ callee: String) -> Int? {
        guard returnsGenericTupleFromX0(callee),
              let signature = DisassembledFunction.splitSignature(callee)
        else { return nil }
        let result = signature.result.trimmingCharacters(in: .whitespaces)
        let elements = DisassembledFunction.splitTopLevelArguments(result.dropFirst().dropLast())
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let generics = genericParameterNames(in: signature.head)
        guard elements.count == 2, let buffer = elements.firstIndex(where: generics.contains),
              wordSizedIntegers.contains(elements[1 - buffer])
        else { return nil }
        return buffer
    }

    /// Whether `type` is a value of one of `generics`, or of an associated
    /// type of one (`A`, `A.Element`), which a generic function takes by
    /// address; `inout A` is an address too.
    static func isGenericValue(_ type: String, _ generics: Set<String>) -> Bool {
        guard !generics.isEmpty else { return false }
        var type = Substring(type.trimmingCharacters(in: .whitespaces))
        if type.hasPrefix("inout ") { type = type.dropFirst("inout ".count) }
        let root = type.split(separator: ".", maxSplits: 1).first.map(String.init) ?? ""
        return generics.contains(root) && type.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }
    }

    /// The type a method of `callee` belongs to: `M.W.take(…)` -> `M.W`.
    /// Nil for a free function or a name this cannot split.
    static func valueMethodReceiver(_ callee: String) -> String? {
        guard let signature = DisassembledFunction.splitSignature(callee),
              let range = DisassembledFunction.outermostArgumentListRange(of: signature.head)
        else { return nil }
        let name = withoutPrivateDiscriminators(String(signature.head[..<range.lowerBound].dropLast()))
        guard name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }),
              let dot = name.lastIndex(of: "."), name[..<dot].contains(".")
        else { return nil }
        return String(name[..<dot])
    }

    /// Whether the metatype of `instance` is one word: a generic
    /// parameter's (`A.Type`, `A1.Type`), which is its metadata pointer, or
    /// a class's, whose metatype is thick. A concrete struct or enum's
    /// metatype is thin and takes no register, and a protocol's carries
    /// witness tables, so neither is placed: `container<A>(keyedBy:
    /// A1.Type)` read `container(?)`.
    static func isOneWordMetatype(_ instance: String, _ generics: Set<String>, _ classTypeIndex: ClassTypeIndex) -> Bool {
        if generics.contains(instance) { return true }
        return classTypeIndex.isClass(instance)
    }

    /// The type parameters a demangled signature head declares in its
    /// generic clause (`M.f<A, B where A: P>(…)`): A and B.
    static func genericParameterNames(in head: String) -> Set<String> {
        guard let range = DisassembledFunction.outermostArgumentListRange(of: head) else { return [] }
        let name = head[..<range.lowerBound].dropLast()
        guard let open = name.firstIndex(of: "<"), name.hasSuffix(">") else { return [] }
        let clause = name[name.index(after: open)..<name.index(before: name.endIndex)]
        let names = (clause.range(of: " where ").map { clause[..<$0.lowerBound] } ?? clause)
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard names.allSatisfy({ $0.wholeMatch(of: #/[A-Z][0-9]*/#) != nil }) else { return [] }
        return Set(names)
    }

    /// Whether `type` names one of `generics` as a whole word.
    static func mentionsGenericParameter(_ type: String, _ generics: Set<String>) -> Bool {
        var word = ""
        for character in type + " " {
            if character.isLetter || character.isNumber || character == "_" || character == "." {
                word.append(character)
            } else {
                if generics.contains(word.split(separator: ".").first.map(String.init) ?? "") && !word.hasPrefix(".") {
                    return true
                }
                word = ""
            }
        }
        return false
    }

    /// The slots of the parameters that fit in registers, and how many
    /// parameters follow them on the stack. Past x7 or v7 a parameter's
    /// words go to the stack, packed to their own alignment, and so does
    /// every parameter after it here: each renders `?`. `_assertionFailure(_:
    /// _:file:line:flags:)` takes ten words, and declined whole it read
    /// x0-x7 as eight arguments.
    static func swiftCallArgumentLayout(
        callee: String, enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex,
        anyContext: Bool = false, fieldMaps: [String: FieldMap] = [:], formalsOnly: Bool = false
    ) -> SwiftArgumentLayout? {
        // A dispatch thunk calls a class method or a protocol requirement
        // through its vtable or witness table: `self` travels in x20 and the
        // formal parameters from x0, and a requirement's Self metadata and
        // witness table come after them. `dispatch thunk of
        // GaugeKit.Gauge.scaled(by:)` with an untracked x0 read
        // `scaled(self: g)`, as if it took nothing.
        let isDispatchThunk = callee.hasPrefix(dispatchThunkPrefix)
        var declared = isDispatchThunk ? String(callee.dropFirst(dispatchThunkPrefix.count)) : callee
        // A subscript getter prints its parameters as a function type,
        // `Grid.subscript.getter : (Swift.Int) -> Swift.Int`, and takes
        // them as a method takes its own.
        if let colon = declared.range(of: ".subscript.getter : ("), !declared[..<colon.lowerBound].contains(" ") {
            declared.replaceSubrange(colon, with: ".subscript(")
        }
        // This describes the candidate without hidden isolation words.
        // Async call enrichment intersects its GP facts with the candidate
        // having two leading words; the printed signature cannot select one.
        // An indirect async result introduces another leading buffer, so
        // only a result proven to travel in registers is laid out here.
        guard let signature = DisassembledFunction.splitSignature(declared),
              !signature.isAsync || SwiftLowering.of(signature.result, enumCaseIndex: enumCaseIndex,
                                                     classTypeIndex: classTypeIndex).isDirect,
              let range = DisassembledFunction.outermostArgumentListRange(of: signature.head)
        else { return nil }
        var name = Substring(Self.withoutPrivateDiscriminators(String(signature.head[..<range.lowerBound].dropLast())))
        let isStatic = name.hasPrefix("static ")
        if isStatic { name = name.dropFirst("static ".count) }
        // The module an extension is declared in does not change how its
        // members are called. The prefix failed the identifier test below, so
        // `static (extension in Foundation):Swift.String.
        // _unconditionallyBridgeFromObjectiveC(Swift.Optional<__C.NSString>)`,
        // one word in x0, went positional and read every register the thunk
        // still held: `(arg1, ?, arg0, arg1, arg2)`. An instance member of a
        // value type stays positional: its `self` words come after the
        // formals, and the `anyContext` layout trims a word still holding its
        // entry value, which there is `self` itself.
        if name.hasPrefix("(extension in "), let close = name.range(of: "):") {
            guard !anyContext else { return nil }
            name = name[close.upperBound...]
        }
        // A generic function's clause (`M.gen<A where A: P>`) names its type
        // parameters. A value of one is passed indirectly, one pointer, and the
        // metadata and witness tables follow the formals, which this lays out
        // without them (swift/docs/ABI/CallingConvention.rst).
        var genericParameters: Set<String> = []
        if let open = name.firstIndex(of: "<"), name.hasSuffix(">") {
            let clause = name[name.index(after: open)..<name.index(before: name.endIndex)]
            let names = (clause.range(of: " where ").map { clause[..<$0.lowerBound] } ?? clause)
                .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard !names.isEmpty, names.allSatisfy({ $0.wholeMatch(of: #/[A-Z][0-9]*/#) != nil }) else { return nil }
            genericParameters = Set(names)
            // A member's own parameters are named in the requirements only
            // (`container<A where A1: Swift.CodingKey>(A1.Type)`: A is the
            // protocol's Self, A1 the method's Key). A demangled type is
            // module-qualified, so a bare `A1` there is a parameter.
            if let whereRange = clause.range(of: " where ") {
                let words = clause[whereRange.upperBound...].split { !($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") }
                for word in words {
                    let root = word.split(separator: ".", maxSplits: 1).first.map(String.init) ?? ""
                    if root.wholeMatch(of: #/[A-Z][0-9]*/#) != nil { genericParameters.insert(root) }
                }
            }
            name = name[..<open]
            // A tuple result with a generic element is not returned through
            // x8: an indirect result beside a direct one, or two indirect ones,
            // take their buffers first, from x0 (GenCall.cpp, `CanUseSRet =
            // false`), and laid out from x0 `split<A>(_: A, _: Int) -> (A,
            // Swift.Int)` read the buffer as its `x`.
            let result = signature.result.trimmingCharacters(in: .whitespaces)
            // `formalsOnly` asks for the formals' own footprint, for a
            // caller that places the buffers itself.
            if !formalsOnly, result.hasPrefix("("), !result.hasPrefix("()"),
               Self.mentionsGenericParameter(result, genericParameters) {
                return nil
            }
        }
        // Operator declarations carry their fixity after the spelling. They
        // retain their declared operands even when their physical ABI cannot
        // be placed, so two unknown equality operands render (?, ?), not ().
        let operatorArity: Int?
        if let fixity = ["infix", "prefix", "postfix"].first(where: { name.hasSuffix(" " + $0) }) {
            operatorArity = fixity == "infix" ? 2 : 1
            name = name.dropLast(fixity.count + 1)
        } else {
            operatorArity = nil
        }
        guard !name.isEmpty, let dot = name.lastIndex(of: ".") else { return nil }
        let context = String(name[..<dot]), member = name[name.index(after: dot)...]
        if operatorArity != nil {
            // This bounded ASCII spelling excludes closure, specialization,
            // witness and other thunk prose after the existing sanctioned
            // dispatch-thunk normalization. Unsupported spellings still decline.
            guard !context.isEmpty, !member.isEmpty,
                  context.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }),
                  context.split(separator: ".", omittingEmptySubsequences: false).allSatisfy({ !$0.isEmpty }),
                  member.allSatisfy({ "/=-+!*%<>&|^?~".contains($0) })
            else { return nil }
        } else {
            // An ordinary qualified identifier only: no `closure #1 in`,
            // `specialization <…> of`, `(X in _HASH)` or thunk prose.
            guard name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." })
            else { return nil }
        }
        let isFreeFunction = !context.contains(".")
        guard anyContext || isDispatchThunk || isFreeFunction || isStatic || member == "init"
                || classTypeIndex.isClass(context)
        else { return nil }

        let parameters = DisassembledFunction.splitTopLevelArguments(signature.head[range])
        if let operatorArity, parameters.count != operatorArity { return nil }
        var layout: [(kind: ScalarParameterClass, registers: Int, type: String)] = []
        var integers = 0, floats = 0, spilled = false
        var stack: [(type: String, kind: ScalarParameterClass)] = []
        var splitStackSizes: [Int] = []
        for parameter in parameters {
            let type = parameterType(parameter)
            let kind: ScalarParameterClass, registers: Int
            if let scalar = scalarParameterClass(parameter, enumCaseIndex: enumCaseIndex,
                                                 classTypeIndex: classTypeIndex) {
                (kind, registers) = (scalar, 1)
            } else if Self.isGenericValue(type, genericParameters) {
                // Its address.
                (kind, registers) = (.integer, 1)
            } else if type.hasSuffix(".Type"), Self.isOneWordMetatype(String(type.dropLast(".Type".count)),
                                                                   genericParameters, classTypeIndex) {
                (kind, registers) = (.integer, 1)
            } else if signature.thrownType == nil, let words = integerRegisterFootprint(ofParameterType: type) {
                (kind, registers) = (.integer, words)
            } else if enumCaseIndex.isSingleCaseEnum(type), !enumCaseIndex.isResilient(type) {
                // A one-case enum has no value to pass and takes no
                // register (GenEnum.cpp, the singleton strategy): it keeps
                // its place in the list, and the parameters after it keep
                // their registers. Left unplaced it took every later one
                // with it: `take(a, .only, b)` read `take(arg0, ?, ?)`. A
                // resilient one is passed by address.
                (kind, registers) = (.aggregate(integers: 0, floats: 0), 1)
            // A complete storage layout does not prove a newly admitted
            // operator's aggregate ABI. A resilient two-Int value is passed
            // by address, so sizing it as two integer registers reads the
            // following operand from x2 instead of x1. Keep such operands
            // and everything after them unplaced. Void is a known ABI shape.
            } else if operatorArity == nil || type == "()" || type == "Swift.Void",
                      let banks = SwiftLowering.aggregateRegisters(
                of: type, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
                (kind, registers) = (.aggregate(integers: banks.integers, floats: banks.floats), 1)
            } else {
                // A struct, tuple, SIMD vector or closure takes registers its
                // name does not give (`Mix { Int, Double, Int }` takes x0, d0,
                // x1), so neither it nor any later parameter can be placed:
                // each renders `?`, as a parameter past x7 does, and the ones
                // before it keep their values. Read by position instead,
                // `fMix(Mix(i: k, d: 1.5, j: 7), 2.0)` rendered `fMix(arg0,
                // 7)`, the 7 as the Double, and `fPt(Pt(x: a, y: 3.0), k)`
                // rendered `fPt(arg1)`, `k` as the Pt.
                stack.append((type, .integer))
                spilled = true
                continue
            }
            switch kind {
            case .integer: integers += registers
            case .floating: floats += registers
            case .aggregate(let x, let v): integers += x; floats += v
            }
            if spilled || integers > 8 || floats > 8 {
                // A StaticString renders only its first word, so it is
                // placed while that word is in a register: the file name
                // of `_assertionFailure(_:_:file:line:flags:)` with a
                // StaticString message starts in x6.
                if !spilled, kind == .integer, type == "Swift.StaticString", integers - registers < 8 {
                    layout.append((kind, 8 - (integers - registers), type))
                    splitStackSizes = [8, 8, 1].suffix(integers - 8)
                } else if !spilled, kind == .integer, twoWordStringTypes.contains(type), integers == 9 {
                    // A String is two lowered words, placed one at a time
                    // (GenCall.cpp, the exploded operands): after seven
                    // integers its first is x7 and its second the first
                    // stack word, `mov x1, x7; ldr x2, [sp]` in the callee.
                    layout.append((kind, 1, type))
                    splitStackSizes = [8]
                } else {
                    stack.append((type, kind))
                }
                spilled = true
            } else {
                layout.append((kind, registers, type))
            }
        }
        return SwiftArgumentLayout(slots: layout, stack: stack, splitStackSizes: splitStackSizes)
    }

    /// A Swift call's parameters: those in registers, then those on the
    /// stack, in order, after the last words (`splitStackSizes`, in bytes)
    /// of a StaticString or String that began in registers.
    struct SwiftArgumentLayout {
        let slots: [(kind: ScalarParameterClass, registers: Int, type: String)]
        let stack: [(type: String, kind: ScalarParameterClass)]
        let splitStackSizes: [Int]
        var unplaced: Int { stack.count }
    }

    /// A source integer word can start at x0 or after two hidden isolation
    /// words. Keep it only when both physical locations carry the same fact.
    /// A shifted word past x7 might be on the stack, whose placement is not
    /// established here. Preserve eight slots so declared arity is unchanged.
    static func asyncIntegerArgumentConsensus(_ values: [AbstractValue]) -> [AbstractValue] {
        (0..<8).map { index in
            guard index + 2 < 8, index + 2 < values.count,
                  values[index] == values[index + 2] else { return .unknown }
            return values[index]
        }
    }

    /// Entry metadata also identifies async accessors and stripped entries.
    /// A resume takes context/results, not the original function's formals.
    static func hasUnprovenAsyncIsolationPrefix(
        callee: String?, target: UInt64?, index: AsyncFuncletIndex
    ) -> Bool {
        if callee?.contains("resume partial function for ") == true { return false }
        if let target, let info = index.funclets[target] {
            if info.kind != nil || info.ordinal != 0 { return false }
            if info.parent == target { return true }
        }
        guard let callee, callee.contains(" async ") else { return false }
        return DisassembledFunction.splitSignature(callee)?.isAsync == true
    }

    /// The byte size of each word a parameter of `type` puts on the stack,
    /// or nil for a type this cannot size. A String is two words; a
    /// StaticString a pointer, a count and a flags byte
    /// (stdlib/public/core/StaticString.swift:77-92).
    static func stackWordSizes(ofParameterType type: String) -> [Int]? {
        switch type {
        case "Swift.Int", "Swift.UInt", "Swift.Int64", "Swift.UInt64": return [8]
        case "Swift.Int32", "Swift.UInt32": return [4]
        case "Swift.Int16", "Swift.UInt16": return [2]
        case "Swift.Int8", "Swift.UInt8", "Swift.Bool": return [1]
        case _ where twoWordStringTypes.contains(type): return [8, 8]
        case "Swift.StaticString": return [8, 8, 1]
        default: return nil
        }
    }

    /// The words of the stack parameters, read from the eight-byte slots a
    /// call's stores fill. Apple arm64 packs each word at the next offset
    /// its own size aligns, where AAPCS64 would round each to eight bytes.
    /// A word is read only from a slot whose store began at its offset with
    /// its width. The first parameter that cannot be read stops the
    /// reading: it and every later one are nil.
    static func stackParameterWords(
        _ layout: SwiftArgumentLayout, stackArguments: [AbstractValue], widths: [Int],
        packed: [Int: PackedStackArgument] = [:]
    ) -> [[AbstractValue]?] {
        var offset = 0
        var readable = true
        func read(_ size: Int) -> AbstractValue? {
            offset = (offset + size - 1) / size * size
            defer { offset += size }
            // A word that begins inside a slot: the store that begins at
            // its own offset with its own width, or nothing.
            guard offset % 8 == 0 else {
                guard let store = packed[offset], store.bytes == size else { return nil }
                return store.value
            }
            let slot = offset / 8
            guard slot < stackArguments.count, slot < widths.count, widths[slot] == size else { return nil }
            return stackArguments[slot]
        }
        for size in layout.splitStackSizes where read(size) == nil { readable = false }
        return layout.stack.map { parameter in
            guard readable, parameter.kind == .integer,
                  let sizes = stackWordSizes(ofParameterType: parameter.type)
            else { readable = false; return nil }
            let words = sizes.map(read)
            guard words.allSatisfy({ $0 != nil }) else { readable = false; return nil }
            return words.compactMap { $0 }
        }
    }

    /// A C function's arguments as its SDK declaration places them, for
    /// one `knownCArity` does not count: an integer or pointer takes the next
    /// x register, a float or double the next v register. Without it
    /// `glVertex3f(x, y, z)`, whose operands are all in v registers, took the
    /// x0 it found. Where a struct goes depends on how it is passed (an HFA
    /// such as CGRect in v registers, a small one in x registers, a large one
    /// by address), so it and every parameter after it are `unplaced`, each
    /// a `?`: `CGRectGetMinY(rect)` took x0 too. An HFA (`D4`, a CGRect)
    /// takes its `n` v registers and renders `?`, and what follows it is
    /// placed; one that does not fit in the v registers left goes on the
    /// stack, so it and what follows are unplaced. Nil for a variadic
    /// declaration, one with only integer parameters or none, or one that
    /// places more parameters than registers.
    static func cPrototypeLayout(
        callee: String
    ) -> (slots: [(kind: ScalarParameterClass, registers: Int, type: String)], unplaced: Int)? {
        DisassembledFunction.cPrototype(of: callee).flatMap(cPrototypeLayout(prototype:))
    }

    static func cPrototypeLayout(
        prototype: DisassembledFunction.CPrototype
    ) -> (slots: [(kind: ScalarParameterClass, registers: Int, type: String)], unplaced: Int)? {
        guard !prototype.isVariadic, prototype.parameters.contains(where: { $0 != "i" }) else { return nil }
        var integers = 0, floats = 0
        var slots: [(kind: ScalarParameterClass, registers: Int, type: String)] = []
        for parameter in prototype.parameters {
            switch parameter {
            case _ where DisassembledFunction.cIntegerParameterTypes[parameter] != nil:
                integers += 1
                slots.append((.integer, 1, DisassembledFunction.cIntegerParameterTypes[parameter] ?? "Swift.Int"))
            case "f": floats += 1; slots.append((.floating, 1, "Swift.Float"))
            case "d": floats += 1; slots.append((.floating, 1, "Swift.Double"))
            default:
                guard parameter.count == 2, let members = Int(parameter.dropFirst()), floats + members <= 8
                else { return (slots, prototype.parameters.count - slots.count) }
                floats += members
                slots.append((.floating, members, ""))
            }
        }
        guard integers <= 8, floats <= 8 else { return nil }
        return (slots, 0)
    }

    /// A value whose every byte is zero: `0`, or a vector register's words
    /// all `0` (`movi v0.2d, #0`).
    static func isAllZero(_ value: AbstractValue) -> Bool {
        switch value {
        case .immediate(0): return true
        case .aggregate(let words): return !words.isEmpty && words.allSatisfy(isAllZero)
        default: return false
        }
    }

    /// The mangled integer scalars: a struct of only these is returned in x
    /// registers, not v registers.
    static let integerScalarMangledTypes: Set<String> = [
        "Si", "Su", "Sb", "s4Int8V", "s5UInt8V", "s5Int16V", "s6UInt16V", "s5Int32V", "s6UInt32V",
        "s5Int64V", "s6UInt64V",
    ]

    /// Whether a struct of this layout comes back in x0 and x1: 9 to 16
    /// bytes of integer scalars only. One with a floating-point field may
    /// come back in v registers instead.
    static func returnsInTwoIntegerRegisters(_ map: FieldMap) -> Bool {
        (9...16).contains(map.instanceSize) && !map.fields.isEmpty
            && map.fields.allSatisfy { integerScalarMangledTypes.contains($0.typeMangledName) }
    }

    /// The two-word String types `swiftCallArgumentSlots` lays out.
    /// `_StringGuts` is String's own two words (`_object: _StringObject`,
    /// stdlib/public/core/StringGuts.swift): `_stringCompareWithSmolCheck`
    /// compares two of them.
    static let twoWordStringTypes: Set<String> = ["Swift.String", "Swift.Optional<Swift.String>", "Swift.String?",
                                                  "Swift._StringGuts"]
    /// The same types as a field record's mangled names spell them.
    static let twoWordStringMangledTypes: Set<String> = ["SS", "SSSg"]

    /// A single native i128, not two independent Swift operands. See the
    /// Darwin PCS's split-i64 rules in AArch64CallingConvention.td.
    private static let wideIntegerParameterTypes: Set<String> = ["Swift.Int128", "Swift.UInt128"]
    private static let wideIntegerRegisterWords = 2
    private static let wideIntegerStackAlignment = 16

    /// The integer registers a parameter that is not a scalar takes, for the
    /// shapes whose footprint the Swift ABI fixes whatever the image holds:
    /// an `inout` address, a String's two words and an Optional scalar's
    /// payload and tag. Nil for anything else.
    static func integerRegisterFootprint(ofParameterType type: String) -> Int? {
        if type.hasPrefix("inout "), type.count > "inout ".count { return 1 }
        if twoWordStringTypes.contains(type) { return 2 }
        // stdlib/public/core/StaticString.swift:77-92: a start pointer (or
        // a scalar), a code-unit count and a flags byte.
        if type == "Swift.StaticString" { return 3 }
        // A function value is its function and its context.
        if SwiftLowering.isThickFunctionValue(type) { return 2 }
        if let payload = optionalScalarPayload(ofParameterType: type) { return payload.bytes == 8 ? 2 : 1 }
        return nil
    }

    /// The payload type and size of an Optional of a fixed-width scalar,
    /// which has no spare bits for nil: Swift passes the payload's bytes, then
    /// a tag byte that is 1 for nil, in integer registers. An eight-byte
    /// payload takes two, the payload in the first (a Double's bits too, not
    /// a d register) and the tag in the second; a narrower one packs both into
    /// one, the tag just above the payload (`Int32?`: bits 32-39). Nil for
    /// any other type.
    static func optionalScalarPayload(ofParameterType type: String) -> (type: String, bytes: Int)? {
        let wrapped: String
        if type.hasPrefix("Swift.Optional<"), type.hasSuffix(">") {
            wrapped = String(type.dropFirst("Swift.Optional<".count).dropLast())
        } else if type.hasSuffix("?") {
            wrapped = String(type.dropLast())
        } else {
            return nil
        }
        switch wrapped {
        case "Swift.Int", "Swift.UInt", "Swift.Int64", "Swift.UInt64", "Swift.Double", "Swift.CGFloat",
             "CoreGraphics.CGFloat":
            return (wrapped, 8)
        case "Swift.Int32", "Swift.UInt32", "Swift.Float": return (wrapped, 4)
        case "Swift.Int16", "Swift.UInt16": return (wrapped, 2)
        case "Swift.Int8", "Swift.UInt8": return (wrapped, 1)
        default: return nil
        }
    }

    /// An Optional scalar argument from its registers, as
    /// `.aggregate([payload, tag])` when the tag is a known 0 or 1, so the
    /// renderer spells the payload or `nil`; a narrower payload's one register
    /// is split at the tag byte first. Unknown otherwise: a payload under an
    /// unknown tag is not that value.
    static func optionalScalarArgument(_ words: [AbstractValue], payloadBytes: Int) -> AbstractValue {
        let payload: AbstractValue, tag: UInt64
        if words.count == 2 {
            guard case .immediate(let bits) = words[1] else { return .unknown }
            (payload, tag) = (words[0], bits & 0xFF)
        } else {
            guard case .immediate(let bits) = words.first, payloadBytes < 8 else { return .unknown }
            let width = UInt64(payloadBytes * 8)
            (payload, tag) = (.immediate(bits & ((1 << width) - 1)), (bits >> width) & 0xFF)
        }
        switch tag {
        case 1: return .aggregate([.immediate(0), .immediate(1)])
        case 0 where payload != .unknown: return .aggregate([payload, .immediate(0)])
        default: return .unknown
        }
    }

    /// Maps each source-parameter index that is a no-payload enum to that enum's
    /// demangled type name, keyed the same way `.argument(index)` is numbered.
    /// This is what lets a `c == .case` comparison over an enum parameter name
    /// the compared tag: the parameter list carries the type, the index carries
    /// the register binding. Empty when the function has no enum parameters or no
    /// demangled signature.
    static func swiftEnumArgumentTypes(
        of function: DisassembledFunction, enumCaseIndex: EnumCaseIndex
    ) -> [Int: String] {
        guard function.objcMethod == nil, let name = function.layoutName,
              Self.isSwiftMangled(function.symbol),
              let signature = DisassembledFunction.splitSignature(name)?.head
        else { return [:] }
        guard let paramsRange = DisassembledFunction.outermostArgumentListRange(of: signature)
        else { return [:] }
        let parameters = DisassembledFunction.splitTopLevelArguments(signature[paramsRange])
        var types: [Int: String] = [:]
        for (index, parameter) in parameters.enumerated() {
            var type = parameter
            if let colon = type.range(of: ": ", options: .backwards) {
                type = String(type[colon.upperBound...])
            }
            type = type.trimmingCharacters(in: .whitespaces)
            if enumCaseIndex.isNoPayloadEnum(type) { types[index] = type }
        }
        return types
    }

    /// The source-parameter indices that are `Swift.Bool`, keyed like
    /// `.argument(index)`. A Bool argument is a 0/1 value, so recognizing it
    /// lets `!b` (lowered `(arg ^ 1) & 1`) fold to `!arg` and `b == true`/`b`
    /// used in a condition read cleanly rather than as a masked integer test.
    static func swiftBoolArgumentIndices(of function: DisassembledFunction) -> Set<Int> {
        guard function.objcMethod == nil, let name = function.layoutName,
              Self.isSwiftMangled(function.symbol),
              let signature = DisassembledFunction.splitSignature(name)?.head
        else { return [] }
        guard let paramsRange = DisassembledFunction.outermostArgumentListRange(of: signature)
        else { return [] }
        let parameters = DisassembledFunction.splitTopLevelArguments(signature[paramsRange])
        var indices: Set<Int> = []
        for (index, parameter) in parameters.enumerated() {
            var type = parameter
            if let colon = type.range(of: ": ", options: .backwards) {
                type = String(type[colon.upperBound...])
            }
            if type.trimmingCharacters(in: .whitespaces) == "Swift.Bool" { indices.insert(index) }
        }
        return indices
    }

    /// The source-parameter indices that are floating-point, plus whether the
    /// function's float type is double-precision. A float immediate is stored as
    /// an IEEE bit pattern; recognizing a float-valued expression (one reaching a
    /// float parameter) lets a literal operand in it render as `3.14` instead of
    /// `0x40091eb851eb851f`. Nil when the function has no floating-point in its
    /// signature, so a non-float body never reinterprets an integer as a float.
    static func swiftFloatArgumentInfo(
        of function: DisassembledFunction
    ) -> (indices: Set<Int>, isDouble: Bool)? {
        guard function.objcMethod == nil, let name = function.layoutName,
              Self.isSwiftMangled(function.symbol),
              let split = DisassembledFunction.splitSignature(name)
        else { return nil }
        let doubles: Set<String> = [
            "Swift.Double", "Swift.Float64", "Swift.CGFloat", "CoreGraphics.CGFloat",
        ]
        let floats: Set<String> = ["Swift.Float", "Swift.Float32", "Swift.Float16"]
        func normalize(_ raw: Substring) -> String {
            var type = String(raw)
            if let colon = type.range(of: ": ", options: .backwards) {
                type = String(type[colon.upperBound...])
            }
            return type.trimmingCharacters(in: .whitespaces)
        }
        var indices: Set<Int> = []
        var sawDouble = false, sawFloat = false
        let signature = split.head
        if let paramsRange = DisassembledFunction.outermostArgumentListRange(of: signature) {
            for (index, parameter) in DisassembledFunction.splitTopLevelArguments(signature[paramsRange]).enumerated() {
                let type = normalize(parameter[...])
                if doubles.contains(type) { indices.insert(index); sawDouble = true }
                else if floats.contains(type) { indices.insert(index); sawFloat = true }
            }
        }
        let returnType = split.result
        if doubles.contains(returnType) { sawDouble = true }
        else if floats.contains(returnType) { sawFloat = true }
        guard sawDouble || sawFloat else { return nil }
        return (indices, sawDouble)
    }

    /// The enum type owning a `…__derived_enum_equals` callee (the compiler's
    /// synthesized enum `Equatable.==`), or nil when the callee isn't that
    /// method. `static Module.Color.__derived_enum_equals` → `Module.Color`.
    static func derivedEnumEqualsType(_ callee: String) -> String? {
        guard let range = callee.range(of: ".__derived_enum_equals") else { return nil }
        var name = String(callee[..<range.lowerBound])
        if let arrow = name.range(of: "→ ", options: .backwards) {
            name = String(name[arrow.upperBound...])
        }
        if name.hasPrefix("static ") { name = String(name.dropFirst("static ".count)) }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// Render an integer immediate for pseudocode. Small non-negatives print as
    /// decimal; a small negative — the two's-complement bit pattern of a signed
    /// value, e.g. `0xffffffffffffffff` for `-1` — prints as a signed decimal so
    /// a negative literal reads as `-1` rather than a 16-digit hex; everything
    /// else (large positives, bit masks, addresses, hashes) prints as hex, where
    /// the bit pattern is what a reader needs.
    ///
    /// The negative window is deliberately narrow (down to `-0x10000`): a genuine
    /// large *unsigned* value near `UInt64.max` must never be relabelled negative,
    /// and real negative literals are overwhelmingly small in magnitude.
    /// Whether a frame address less a size (`frame - n`, nested for
    /// successive allocations) subtracts a size with an unknown part.
    static func sizeIsUnknown(_ value: AbstractValue) -> Bool {
        func unknownPart(_ value: AbstractValue) -> Bool {
            switch value {
            case .unknown, .callResultHigh, .loadedThrough, .loadedFrom, .selfIsaSnapshot, .genericWitnessTable,
                 .existentialWitnessTable: return true
            case .binary(_, let lhs, let rhs): return unknownPart(lhs) || unknownPart(rhs)
            case .unary(_, let operand): return unknownPart(operand)
            default: return false
            }
        }
        guard case .binary(.subtract, let lhs, let rhs) = value, !ValueTracer.containsFrame(rhs) else { return false }
        return unknownPart(rhs) || sizeIsUnknown(lhs)
    }

    static func renderImmediate(_ v: UInt64) -> String {
        if v < 4096 { return String(v) }
        let signed = Int64(bitPattern: v)
        if signed < 0, signed >= -0x1_0000 { return String(signed) }
        return "0x" + String(v, radix: 16)
    }

    /// Name a loop-carried induction variable by id — `i`, `j`, `k`, then `i3`, …
    /// (skips `l`/`m`/`n`, which read poorly next to `1` and common loop bounds).
    /// `var i = 3`, or `var i = arg0` for a counter that starts from an
    /// argument.
    static func loopDeclaration(_ binding: LoopInitialization) -> String {
        "var \(binding.name) = \(binding.argument.map { "arg\($0)" } ?? renderImmediate(binding.value))"
    }

    static func inductionVariableName(_ id: Int) -> String {
        ["i", "j", "k"].indices.contains(id) ? ["i", "j", "k"][id] : "i\(id)"
    }

    /// A constant rendered per its declared type: a `Bool` as `true`/`false`, a
    /// floating-point value as its decimal. A float immediate holds the IEEE-754
    /// bit pattern, which as raw hex (`0x400921f9f01b866e`) reads like a garbage
    /// address; interpreting the bits per the type recovers `3.14159`. Nil when
    /// the type isn't one whose constants need a typed reading — the caller then
    /// falls back to the plain integer rendering.
    /// The standard library's literal initializer, which -Onone calls for
    /// every String literal with its bytes, their count and whether they are
    /// ASCII.
    static let builtinStringLiteralInit =
        "Swift.String.init(_builtinStringLiteral: Builtin.RawPointer, utf8CodeUnitCount: Builtin.Word, isASCII: Builtin.Int1)"

    /// A computed result of a narrow integer type is its register's low bits
    /// at the type's signedness: the caller reads no more. Rendered whole,
    /// `add16(_ x: UInt16) -> UInt16 { x &+ 72 }` read `return (((arg0 &
    /// 0xffffffff) + 72) & 0xffffffff)`, which is 0x10047 for 0xffff where
    /// the function returns 0x47. Existing masks and sign extensions stay
    /// idempotent. Legacy callers leave atoms unchanged; ABI-qualified scalar
    /// views opt into them only after proving the available physical bits.
    static func narrowedResult(_ value: AbstractValue, type: String, includingAtoms: Bool = false) -> AbstractValue {
        let widths: [String: (bits: Int, signed: Bool)] = [
            "Swift.Int8": (8, true), "Swift.Int16": (16, true), "Swift.Int32": (32, true),
            "Swift.UInt8": (8, false), "Swift.UInt16": (16, false), "Swift.UInt32": (32, false),
        ]
        guard let (bits, signed) = widths[type] else { return value }
        switch value {
        case .binary, .unary: break
        default: if !includingAtoms { return value }
        }
        let mask = (UInt64(1) << UInt64(bits)) - 1
        let shift = UInt64(64 - bits)
        // A mask covering the whole width says nothing the narrowing does not.
        var inner = value
        if case .binary(.bitAnd, let masked, .immediate(let existing)) = value, existing & mask == mask {
            inner = masked
        }
        if signed {
            if case .binary(.arithmeticShiftRight, .binary(.shiftLeft, _, .immediate(let left)), .immediate(let right)) = value,
               left == right, left >= shift {
                return value
            }
            return .binary(.arithmeticShiftRight, .binary(.shiftLeft, inner, .immediate(shift)), .immediate(shift))
        }
        if case .binary(.bitAnd, _, .immediate(let existing)) = value, existing <= mask { return value }
        return .binary(.bitAnd, inner, .immediate(mask))
    }

    /// The argument types a narrow-value proof may use. With no signature
    /// each of x0 to x7 is a whole 64-bit word of no known sign; a typed
    /// formal keeps its own type. An Objective-C method's arguments are
    /// typed by its encoding and numbered from x2, so they are left alone.
    static func registerWordArgumentTypes(
        _ types: [Int: ValueType], isObjCMethod: Bool, signatureKnown: Bool
    ) -> [Int: ValueType] {
        guard !isObjCMethod, !signatureKnown else { return types }
        let word = ValueType(category: .integer, width: 64, signedness: .unknownSign)
        return Dictionary(uniqueKeysWithValues: (0 ..< generalArgumentRegisterCount).map { ($0, word) })
            .merging(types) { _, typed in typed }
    }

    /// A C integer formal reads only its declared low bits. A source atom
    /// wider than that formal still needs truncation; an already typed atom
    /// of the same width and signedness does not. Unproved physical bits
    /// decline before producer-use collection, preserving the call itself.
    static func cIntegerArgumentValue(
        _ value: AbstractValue, type: String, arguments: [Int: ValueType],
        atomType: (AbstractValue) -> ValueType? = { _ in nil }
    ) -> AbstractValue {
        integerScalarValue(value, type: type, arguments: arguments, atomType: atomType)
    }

    /// A source scalar view may consume only the physical bits its operands
    /// prove. Additional atom types must describe the producing ABI, not the
    /// consumer's desired type; in particular a narrow result has no implied
    /// extension into the rest of its register.
    static func integerScalarValue(
        _ value: AbstractValue, type: String, arguments: [Int: ValueType],
        atomType: (AbstractValue) -> ValueType? = { _ in nil }
    ) -> AbstractValue {
        func knownType(_ atom: AbstractValue) -> ValueType? {
            switch atom {
            case .argument(let index): return arguments[index]
            case .callResult, .awaitResult, .selfFieldValue, .argumentField: return atomType(atom)
            default: return nil
            }
        }
        let bits: Int
        let signed: Bool
        switch type {
        case "Swift.Int8": (bits, signed) = (8, true)
        case "Swift.Int16": (bits, signed) = (16, true)
        case "Swift.Int32": (bits, signed) = (32, true)
        case "Swift.UInt8": (bits, signed) = (8, false)
        case "Swift.UInt16": (bits, signed) = (16, false)
        case "Swift.UInt32": (bits, signed) = (32, false)
        default: return value
        }
        // A computed comparison is a complete 0/1 word, as the tracer's
        // width normalization and range proof also require. Its operands may
        // remain opaque; that does not leave garbage above the result bit.
        // A bare source Bool argument has no such physical-word guarantee.
        if ValueTracer.isCompleteBooleanWord(value) { return value }
        // Constants retain the typed literal path, including negative spelling.
        if case .immediate = value { return value }
        if knownType(value) == (signed ? .signedInteger(bits) : .unsignedInteger(bits)) {
            return value
        }
        func knowsLowBits(_ value: AbstractValue, _ needed: Int, depth: Int = 0) -> Bool {
            if needed == 0 { return true }
            guard depth < 8 else { return false }
            func knows(_ operand: AbstractValue, _ width: Int) -> Bool {
                knowsLowBits(operand, width, depth: depth + 1)
            }
            switch value {
            case .immediate: return true
            case .argument, .callResult, .awaitResult, .selfFieldValue, .argumentField:
                guard let type = knownType(value), type.category == .integer,
                      let width = type.width else { return false }
                return width >= needed
            case .binary(let operation, _, _) where operation.isComparison:
                return true // a computed 0/1 word also remains complete inside a mask or select
            case .binary(.bitAnd, let inner, .immediate(let mask)):
                let used = mask & (needed == 64 ? UInt64.max : (UInt64(1) << needed) - 1)
                return knows(inner, 64 - used.leadingZeroBitCount)
            case .binary(let op, let lhs, let rhs):
                switch op {
                case .add, .subtract, .multiply, .bitAnd, .bitOr, .bitXor:
                    return knows(lhs, needed) && knows(rhs, needed)
                case .shiftLeft, .shiftRight, .arithmeticShiftRight:
                    guard case .immediate(let shift) = rhs else {
                        // A shift by a register (`lsl w0, w0, w1`): the
                        // count must be whole. Left, bit i of the result
                        // comes from bit i - count, never from above i;
                        // right, from any higher bit.
                        return knows(rhs, 64) && knows(lhs, op == .shiftLeft ? needed : 64)
                    }
                    guard shift < 64 else { return false }
                    return knows(lhs, op == .shiftLeft ? max(0, needed - Int(shift)) : min(64, needed + Int(shift)))
                default: return false
                }
            case .unary(.byteSwap(let group), let inner):
                // `rev`/`rev16` swap the bytes within each `group` bits, so
                // a bit of the result comes from its own group alone.
                guard group > 0 else { return false }
                return knows(inner, min(64, (needed + group - 1) / group * group))
            case .unary(.bitReverse(let width), let inner):
                // `rbit` takes the low bits from the top of its operand.
                return needed <= width && knows(inner, width)
            case .unary(.bitPattern(let width), _):
                // The tracer has already projected the FP register to this
                // exact bit pattern. The integer expression has zero upper
                // bits even when a narrower physical FP result did not.
                return [16, 32, 64].contains(width)
            case .unary(.negate, let inner), .unary(.bitwiseNot, let inner):
                return knows(inner, needed)
            case .select(let condition, let yes, let no):
                return knows(condition, 64) && knows(yes, needed) && knows(no, needed)
            default:
                // In particular, a call's logical result does not prove its
                // register's upper bits. C result widths remain independent.
                return false
            }
        }
        guard knowsLowBits(value, bits) else { return .unknown }
        return narrowedResult(value, type: type, includingAtoms: true)
    }

    /// ABI precision applies only to already-proven SIMD seeds. It never
    /// creates an argument location or supplies unused upper register bits.
    static func entryFloatingWidths(
        _ entry: MethodEntryConvention?, argumentTypes: [Int: ValueType],
        objcMethod: ObjCMethodBinding? = nil, fieldMap: FieldMap? = nil,
        argumentFieldMaps: [Int: FieldMap] = [:]
    ) -> [String: Int] {
        var arguments = argumentTypes.compactMapValues { type in
            type.category == .floatingPoint ? type.width : nil
        }
        if let method = objcMethod {
            arguments = [:]
            if let types = ObjCArgumentABI.parameterTypes(encoding: method.typeEncoding, argumentCount: method.argumentCount) {
                for (index, type) in types.enumerated() {
                    if type == "f" { arguments[index] = 32 }
                    else if type == "d" { arguments[index] = 64 }
                }
            }
        }
        func fieldWidth(_ map: FieldMap?, offset: Int) -> Int? {
            guard let map, let field = map.fields.first(where: { $0.offset == offset }),
                  case .success(.whole(_, let mangled)) = map.lookup(offset: offset, bytes: field.bytes)
            else { return nil }
            let type = FieldMap.printableTypeName(mangled: mangled, resolved: map.fieldTypeNames[field.name])
            switch (type, field.bytes) {
            case ("s7Float16V", 2), ("Swift.Float16", 2): return 16
            case ("Sf", 4), ("Swift.Float", 4): return 32
            case ("Sd", 8), ("Swift.Double", 8): return 64
            default: return nil
            }
        }
        func width(_ value: AbstractValue) -> Int? {
            switch value {
            case .argument(let index): return arguments[index]
            case .argumentField(let index, let offset): return fieldWidth(argumentFieldMaps[index], offset: offset)
            case .selfFieldValue(let offset): return fieldWidth(fieldMap, offset: offset)
            default: return nil
            }
        }
        func seeds(_ values: [String: AbstractValue]) -> [String: Int] {
            values.compactMapValues(width).filter { $0.key.hasPrefix("v") && [16, 32, 64].contains($0.value) }
        }
        switch entry {
        case .swiftInstance(let map, _, _):
            return seeds(map.mapValues { .argument($0) })
        case .swiftFunction(let map, _, _, _, let fields):
            var values = map.mapValues { AbstractValue.argument($0) }
            for (key, field) in fields where field.count == 2 {
                values[key] = .argumentField(argument: field[0], offset: field[1])
            }
            return seeds(values)
        case .objectiveC(_, let map), .objectiveCInitializer(_, let map):
            return seeds((map ?? [:]).mapValues { .argument($0) })
        case .swiftValueInstance(let values): return seeds(values)
        case .asyncFunclet(let base, let overlay):
            var widths = entryFloatingWidths(base, argumentTypes: argumentTypes, objcMethod: objcMethod,
                                             fieldMap: fieldMap, argumentFieldMaps: argumentFieldMaps)
            for key in overlay.keys { widths[key] = nil }
            widths.merge(seeds(overlay), uniquingKeysWith: { _, new in new })
            return widths
        case nil: return [:]
        }
    }

    /// Exact scalar types only: a one-register aggregate's bank does not
    /// establish that its logical value has a numeric bitPattern.
    static func scalarFloatingWidth(_ type: String) -> Int? {
        switch type {
        case "Swift.Double", "Swift.Float64", "Swift.CGFloat", "CoreGraphics.CGFloat": 64
        case "Swift.Float", "Swift.Float32": 32
        case "Swift.Float16": 16
        default: nil
        }
    }

    /// In a proven floating context, an immediate (including each selected
    /// arm) is IEEE bits. Other scalar types keep their existing meaning.
    static func floatingPointValue(_ value: AbstractValue, type: String) -> AbstractValue {
        guard let bits = scalarFloatingWidth(type) else { return value }
        return ValueTracer.floatOperand(value, bits: bits)
    }

    /// Decimal NaN spelling discards its sign, signaling bit and payload.
    /// Classify its raw encoding before any FP conversion (including half to
    /// single), and construct precisely that value at its original width.
    static func renderFloatingConstant(bits: UInt64, width: Int, explicitWidth: Bool = false) -> String? {
        let format: (name: String, exponent: UInt64, fraction: UInt64, pattern: UInt64)
        switch width {
        case 64: format = ("Double", 0x7ff0000000000000, 0x000fffffffffffff, bits)
        case 32: format = ("Float", 0x7f800000, 0x007fffff, bits & 0xffffffff)
        case 16: format = ("Float16", 0x7c00, 0x03ff, bits & 0xffff)
        default: return nil
        }
        if format.pattern & format.exponent == format.exponent,
           format.pattern & format.fraction != 0 {
            return "\(format.name)(bitPattern: 0x\(String(format.pattern, radix: 16)))"
        }
        let decimal: String = switch width {
        case 64: String(Double(bitPattern: format.pattern))
        case 32: String(Float(bitPattern: UInt32(format.pattern)))
        default: String(Float(Float16(bitPattern: UInt16(format.pattern))))
        }
        // A typed argument/return supplies its literal's precision. Inside an
        // expression it can instead default to Double: Double(0.1) differs
        // from widening the Float whose bits are 0x3dcccccd.
        return explicitWidth && width < 64 ? "\(format.name)(\(decimal))" : decimal
    }

    static func renderTypedConstant(bits: UInt64, type: String) -> String? {
        switch type {
        case "Swift.Bool":
            if bits == 0 { return "false" }
            if bits == 1 { return "true" }
            return nil
        case "Swift.Double", "Swift.Float64", "Swift.CGFloat", "CoreGraphics.CGFloat":
            return renderFloatingConstant(bits: bits, width: 64)
        case "Swift.Float", "Swift.Float32":
            return renderFloatingConstant(bits: bits, width: 32)
        case "Swift.Float16":
            return renderFloatingConstant(bits: bits, width: 16)
        // A narrow integer is its register's low bits, read at the declared
        // signedness: the callee reads no more, and the caller may leave the
        // rest as it likes. Read whole, `takeNarrow(-1, -2, -3, …)` rendered
        // `takeNarrow(255, 0xfffe, 0xfffffffd, …)`.
        case "Swift.Int8": return String(Int8(truncatingIfNeeded: bits))
        case "Swift.Int16": return String(Int16(truncatingIfNeeded: bits))
        case "Swift.Int32": return String(Int32(truncatingIfNeeded: bits))
        case "Swift.UInt8": return renderImmediate(UInt64(UInt8(truncatingIfNeeded: bits)))
        case "Swift.UInt16": return renderImmediate(UInt64(UInt16(truncatingIfNeeded: bits)))
        case "Swift.UInt32": return renderImmediate(UInt64(UInt32(truncatingIfNeeded: bits)))
        default:
            return nil
        }
    }

    /// For a nonmutating instance method of a small HFA-float struct, the SIMD
    /// register → `self` field-offset map to seed (plus the resolved self type
    /// and its field map, so the fields name). `self` arrives decomposed across
    /// `d0…` in that ABI; this is what lets `Vec2.magnitude()` read `self.x`.
    ///
    /// Two structural guards keep it from fabricating: the demangled name must be
    /// an instance method (not `static`, not `.init`) of a type whose layout is a
    /// genuine HFA (`FieldMap.homogeneousFloatFieldOffsets`), and the body must
    /// never use `x20` as a memory base — a `[x20, …]` access proves `self` is the
    /// pointer form (a mutating or indirectly-passed struct, or a class), where
    /// decomposing SIMD registers would be wrong.
    /// Whether a value is built only from constants, addresses, arguments,
    /// self's fields and frame addresses, through arithmetic, selects and
    /// loads: no call's result, and nothing else a comment could not spell
    /// without repeating a statement.
    ///
    /// With `callSites`, a call's result is allowed and its site collected:
    /// the caller binds each (`let r0 = use(…)`) so the comment names the
    /// binding instead of spelling the call a second time.
    /// Whether x0 at a return is only what calls left there: a call's
    /// result, or a choice between such on different paths (`if (a) f();
    /// else g();` ends with one or the other in x0, as does a function
    /// that returns one of them: the code is the same). A float-returning
    /// C function under UBSan read `x0 = (… ? r1 : r0)`, its handler's or
    /// its last call's leftover, while its result was in d0.
    static func isLeftoverResult(_ value: AbstractValue) -> Bool {
        switch value {
        case .callResult: true
        case .select(_, let whenTrue, let whenFalse): isLeftoverResult(whenTrue) && isLeftoverResult(whenFalse)
        default: false
        }
    }

    static func isCallFreeValue(_ value: AbstractValue, callSites: UnsafeMutablePointer<Set<UInt64>>? = nil) -> Bool {
        switch value {
        case .immediate, .address, .argument, .argumentField, .selfFieldValue, .frame, .local:
            return true
        case .callResult(let site):
            guard let callSites else { return false }
            callSites.pointee.insert(site)
            return true
        case .binary(_, let lhs, let rhs):
            return isCallFreeValue(lhs, callSites: callSites) && isCallFreeValue(rhs, callSites: callSites)
        case .unary(_, let operand), .loadedFrom(let operand, _):
            return isCallFreeValue(operand, callSites: callSites)
        case .select(let condition, let whenTrue, let whenFalse):
            return isCallFreeValue(condition, callSites: callSites) && isCallFreeValue(whenTrue, callSites: callSites)
                && isCallFreeValue(whenFalse, callSites: callSites)
        default:
            return false
        }
    }

    /// Whether the straight-line code at the entry reads one of `registers`
    /// (`x<n>` or `v<n>`) before writing it: the register is an input.
    /// Stops at the first call or branch, where nothing is proven.
    static func readsAtEntry(_ registers: Set<String>, in function: DisassembledFunction) -> Bool {
        var written: Set<String> = []
        for insn in function.instructions {
            guard insn.controlFlow == .sequential || insn.controlFlow == nil, let detail = insn.detail else { return false }
            var writes: [String] = []
            for info in detail.operands {
                switch info.operand {
                case .register(let register):
                    if info.isRead, registers.contains(register.key), !written.contains(register.key) { return true }
                    if info.isWritten { writes.append(register.key) }
                case .memory(let base, let index, _):
                    for register in [base, index].compactMap({ $0 })
                    where registers.contains(register.key) && !written.contains(register.key) { return true }
                default: break
                }
            }
            written.formUnion(writes)
        }
        return false
    }

    static func swiftValueTypeSelfFields(
        of function: DisassembledFunction, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex
    ) -> (typeName: String, fieldMap: FieldMap,
          seeded: [String: AbstractValue], argumentFieldMaps: [Int: FieldMap])? {
        guard function.objcMethod == nil, let name = function.analysisName,
              Self.isSwiftMangled(function.symbol), !name.hasPrefix("static ")
        else { return nil }

        // Two shapes: a method (`Type.method(params) -> Ret`) or a computed
        // property's getter (`Type.property.getter : Ret`, which takes no explicit
        // parameters). `.modify`/`.read` accessors are coroutines whose self is
        // the x20 pointer, so they are excluded.
        let selfTypeName: String
        let parameters: [String]
        if let signature = DisassembledFunction.splitSignature(name)?.head {
            guard let paramsRange = DisassembledFunction.outermostArgumentListRange(of: signature)
            else { return nil }
            let qualifiedMethod = signature[..<signature.index(before: paramsRange.lowerBound)]
            guard let dot = qualifiedMethod.lastIndex(of: ".") else { return nil }
            let methodName = qualifiedMethod[qualifiedMethod.index(after: dot)...]
            guard methodName != "init", !methodName.isEmpty else { return nil }
            selfTypeName = String(qualifiedMethod[..<dot])
            parameters = DisassembledFunction.splitTopLevelArguments(signature[paramsRange])
        } else {
            var base = name
            if let colon = base.range(of: " : ") { base = String(base[..<colon.lowerBound]) }
            guard base.hasSuffix(".getter") else { return nil }
            base = String(base.dropLast(".getter".count)) // Type.property
            guard let propertyDot = base.lastIndex(of: "."),
                  case let typePart = String(base[..<propertyDot]), !typePart.isEmpty,
                  base.index(after: propertyDot) < base.endIndex
            else { return nil }
            selfTypeName = typePart
            parameters = []
        }

        // The type must be a register-passed value struct — a float HFA (self in
        // SIMD registers) or a small integer struct (self in x0[/x1]) — and `self`
        // must not be accessed through x20 (which would be the pointer form).
        guard let selfMap = Self.namedFieldMap(selfTypeName, in: fieldMaps),
              !function.instructions.contains(where: { $0.text.contains("[x20") })
        else { return nil }

        // A nonmutating value `self` is the last ordinary parameter: the formal
        // arguments fill each register bank first, and an HFA `self` follows
        // them in the SIMD bank. Seeding it first labelled `scaled(_ factor:)`'s
        // d0 as self.x (native: d0 = factor, d1/d2 = self). Any non-float-scalar,
        // non-HFA parameter bails the whole decomposition so the register
        // assignment can't drift. (Recovered from the pre-merge stash 983aa25.)
        var seeded: [String: AbstractValue] = [:]
        var floatIndex = 0
        var integerIndex = 0
        let floatingSelfOffsets = selfMap.homogeneousFloatFieldOffsets
        // A small integer struct's self follows its formals in the general
        // registers: `g(_ k:)` takes k in x0 and self.s in x1, and `h(_ a:,
        // _ b:)` self.s in x2. Seeded only when every formal is one register
        // (the loop below declines anything else), after the last of them.
        var integerSelfAfterFormals: [Int]?
        // A struct of scalars in both banks: each field follows the formals
        // in its own bank.
        var mixedSelfAfterFormals: [(offset: Int?, isFloat: Bool)]?
        // The name does not say `mutating`, and a mutating method takes the
        // value's address in x20 with these registers dead. The ordered
        // placement is taken only where the body reads one of them before
        // writing it.
        var needsEntryRead = false
        var selfRegisters: Set<String> = []
        if floatingSelfOffsets != nil {
            // Seeded after the formal arguments, below.
        } else if let selfOffsets = selfMap.wordIntegerFieldOffsetsInRegisters, !parameters.isEmpty {
            integerSelfAfterFormals = selfOffsets
        } else if let selfOffsets = selfMap.wordIntegerFieldOffsetsInRegisters, parameters.isEmpty {
            // A small integer struct shares the general-register bank with its
            // parameters, and (unlike a float HFA in its own SIMD bank) `self`
            // there is passed AFTER the formal parameters — so seeding it as x0/x1
            // is only safe when there are none. Restrict to getters; a method with
            // parameters declines rather than mis-assign registers (which would
            // mis-reconstruct a non-commutative body like `a * k + b`).
            for offset in selfOffsets {
                seeded["x\(offset / 8)"] = .selfFieldValue(offset: offset)
            }
            integerIndex = selfOffsets.count
        } else if let banks = selfMap.mixedScalarFieldBanksInRegisters {
            mixedSelfAfterFormals = banks
        } else if let registers = SwiftLowering.directReceiverRegisters(
            of: selfMap, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
            mixedSelfAfterFormals = registers
            needsEntryRead = true
        } else {
            return nil
        }
        var argumentFieldMaps: [Int: FieldMap] = [:]
        for (parameter, index) in zip(parameters, parameters.indices) {
            switch Self.scalarParameterClass(parameter) {
            case .integer:
                guard integerIndex < 8 else { return nil }
                seeded["x\(integerIndex)"] = .argument(index); integerIndex += 1
            case .floating:
                guard floatIndex < 8 else { return nil }
                seeded["v\(floatIndex)"] = .argument(index); floatIndex += 1
            case .aggregate?:
                // `scalarParameterClass` classifies scalars only.
                return nil
            case nil:
                // The only other shape we decompose is an HFA-float struct.
                guard let map = Self.namedFieldMap(Self.parameterType(parameter), in: fieldMaps),
                      let offsets = map.homogeneousFloatFieldOffsets,
                      floatIndex + offsets.count <= 8
                else { return nil }
                for offset in offsets {
                    seeded["v\(floatIndex)"] = .argumentField(argument: index, offset: offset)
                    floatIndex += 1
                }
                argumentFieldMaps[index] = map
            }
        }
        if let integerSelfAfterFormals {
            guard integerIndex + integerSelfAfterFormals.count <= 8 else { return nil }
            for (word, offset) in integerSelfAfterFormals.enumerated() {
                seeded["x\(integerIndex + word)"] = .selfFieldValue(offset: offset)
            }
        }
        if let mixedSelfAfterFormals {
            for field in mixedSelfAfterFormals {
                if field.isFloat {
                    guard floatIndex < 8 else { return nil }
                    selfRegisters.insert("v\(floatIndex)")
                    seeded["v\(floatIndex)"] = field.offset.map { .selfFieldValue(offset: $0) }; floatIndex += 1
                } else {
                    guard integerIndex < 8 else { return nil }
                    selfRegisters.insert("x\(integerIndex)")
                    seeded["x\(integerIndex)"] = field.offset.map { .selfFieldValue(offset: $0) }; integerIndex += 1
                }
            }
            if needsEntryRead, !Self.readsAtEntry(selfRegisters, in: function) { return nil }
        }
        if let floatingSelfOffsets {
            guard floatIndex + floatingSelfOffsets.count <= 8 else { return nil }
            for offset in floatingSelfOffsets {
                seeded["v\(floatIndex)"] = .selfFieldValue(offset: offset)
                floatIndex += 1
            }
        }
        return (selfMap.typeName, selfMap, seeded, argumentFieldMaps)
    }

    /// A demangled parameter's type, with any `label:` prefix removed.
    /// The elements of a tuple formal, each with the name its field has in
    /// source: its label, or its position. Nil for anything that is not a
    /// tuple of two or more elements: a function type, a parenthesized
    /// type, or an `inout` tuple (an address).
    static func tupleElements(ofParameter parameter: String) -> [(label: String, type: String)]? {
        var text = Substring(withoutOwnership(parameter))
        // An argument label before the tuple: `p: (a: Swift.Int, b: Swift.Int)`.
        if let label = text.firstMatch(of: #/^[A-Za-z_][A-Za-z0-9_]*: (?=\()/#) { text = text[label.range.upperBound...] }
        // One group that spans the whole text: `(A) -> B` and `(A)(B)` end
        // in a group that does not start at the first parenthesis.
        let whole = String(text)
        guard whole.hasPrefix("("), whole.hasSuffix(")"),
              let group = DisassembledFunction.outermostArgumentListRange(of: whole),
              group.lowerBound == whole.index(after: whole.startIndex),
              group.upperBound == whole.index(before: whole.endIndex)
        else { return nil }
        let parts = DisassembledFunction.splitTopLevelArguments(whole[group])
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 2 else { return nil }
        var elements: [(label: String, type: String)] = []
        for (position, part) in parts.enumerated() {
            if let label = part.firstMatch(of: #/^([A-Za-z_][A-Za-z0-9_]*): /#) {
                elements.append((String(label.1), String(part[label.range.upperBound...])))
            } else {
                elements.append((String(position), part))
            }
        }
        return elements
    }

    static func parameterType(_ parameter: String) -> String {
        if let colon = parameter.range(of: ": ", options: .backwards) {
            return withoutOwnership(String(parameter[colon.upperBound...]))
        }
        return withoutOwnership(parameter)
    }

    /// A parameter's type without its ownership specifier, which says who
    /// releases the value, not how it travels: `__owned Swift.Array<A>` is
    /// the Array's one word (`_finalizeUninitializedArray`, whose argument
    /// is the array literal being built).
    static func withoutOwnership(_ type: String) -> String {
        var type = Substring(type.trimmingCharacters(in: .whitespaces))
        for specifier in ["__owned ", "__shared ", "__consuming ", "consuming ", "borrowing "]
        where type.hasPrefix(specifier) {
            type = type.dropFirst(specifier.count)
        }
        return String(type)
    }

    /// A synchronous free function returning five independent Swift.UInt64
    /// components cannot use the combined native result/error register schema.
    /// The loadable layout exceeds Swift's four-component register budget;
    /// an address-only formal also requires separate typed-error storage.
    /// This is a veto on x0, not proof of the transport of any other result.
    static func hasIndirectFiveWordTypedThrowResult(
        _ function: DisassembledFunction, fieldMaps: [String: FieldMap]
    ) -> Bool {
        guard function.source == .symbol, function.objcMethod == nil else { return false }
        let symbol = function.symbol
        let mangled = symbol.hasPrefix("_$s") ? String(symbol.dropFirst()) : symbol
        guard mangled.hasPrefix("$s"),
              let global = try? demangleAsNode(mangled), global.kind == .global, global.children.count == 1,
              let declaration = global.children.first, declaration.kind == .function,
              let context = declaration.children.first, context.kind == .module, let module = context.text,
              let typeNode = declaration.children.last, typeNode.kind == .type,
              typeNode.children.count == 1,
              let type = typeNode.children.first, type.kind == .functionType,
              !type.children.contains(where: { $0.kind == .asyncAnnotation }),
              type.children.contains(where: { $0.kind == .typedThrowsAnnotation }),
              let resultNode = type.children.first(where: { $0.kind == .returnType }),
              resultNode.children.count == 1,
              let resultType = resultNode.children.first, resultType.kind == .type,
              resultType.children.count == 1, let result = resultType.children.first,
              result.kind == .structure, result.children.count == 2,
              let owner = result.children.first, owner.kind == .module, owner.text == module,
              let name = result.children.last, name.kind == .identifier, let nominal = name.text,
              let map = fieldMaps["\(module).\(nominal)"],
              map.isStruct == true, map.isGeneric == false, map.trustLimitReason == nil,
              map.instanceSize == 40, map.trustedOffsetLimit == 40
        else { return false }

        let fields = map.fields
        guard fields.count == 5 else { return false }
        return fields.enumerated().allSatisfy { index, field in
            guard field.offset == index * 8, field.bytes == 8 else { return false }
            let spelling = FieldMap.printableTypeName(
                mangled: field.typeMangledName, resolved: map.fieldTypeNames[field.name])
            return spelling == "s6UInt64V" || spelling == "Swift.UInt64"
        }
    }

    /// The general register a typed-throwing function receives its error
    /// buffer in: the one after its formals, where the error cannot share
    /// the result's registers and goes through memory instead
    /// (`AbstractValue.typedErrorBuffer`). `one(_ k: Int) throws(E) -> Big`,
    /// with a five-word Big, is `(sret x8, i64 k, …, ptr error)`: the
    /// buffer in x1.
    ///
    /// Nil unless the result is proven indirect
    /// (`hasIndirectFiveWordTypedThrowResult`, which also requires a
    /// synchronous function that is not generic, named by its own symbol),
    /// the error is a no-payload enum of this image, whose tag is one
    /// byte, and every formal is one register of its own, general or
    /// floating-point: a float formal takes none of the general ones.
    static func typedErrorBufferRegister(
        of function: DisassembledFunction, entry: MethodEntryConvention?, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex
    ) -> Int? {
        // The printed signature first: nearly no function throws a typed
        // error, and the layout proof demangles the symbol.
        guard let errorType = function.analysisName.flatMap(DisassembledFunction.splitSignature)?.thrownType,
              hasIndirectFiveWordTypedThrowResult(function, fieldMaps: fieldMaps),
              enumCaseIndex.isNoPayloadEnum(errorType), !enumCaseIndex.isResilient(errorType),
              let formals = formalCount(of: function)
        else { return nil }
        // The general registers of the formals: every formal is one
        // register of either bank, and the general ones are x0 on.
        var scalars: [String: Int] = [:]
        switch entry {
        case nil where formals == 0: break
        case .swiftFunction(let registers, let metadata, let tables, let existentials, let fields)?
            where metadata.isEmpty && tables.isEmpty && existentials.isEmpty && fields.isEmpty:
            scalars = registers
        default: return nil
        }
        let general = scalars.keys.filter { $0.hasPrefix("x") }.count
        guard scalars.count == formals, general < generalArgumentRegisterCount,
              (0 ..< general).allSatisfy({ scalars["x\($0)"] != nil })
        else { return nil }
        return general
    }

    /// Whether a thrown typed error is proven to travel in x0, beside a flag
    /// in x21. IRGen returns the error in the result's registers only when
    /// the result is direct too; an indirect SIL result, a result of more
    /// than four registers or an error that is not all integers each moves
    /// the error to a buffer the caller passes, and x0 at the throw is then
    /// undefined (swift/lib/IRGen/GenCall.cpp, `combineResultAndTypedErrorType`
    /// and the `addOpaquePointerParameter` after the error result). A direct
    /// error takes the first integer slot of the combined result, which is
    /// x0 whatever the result's own registers are.
    ///
    /// Proven for a synchronous declaration named by its own symbol, whose
    /// error is a no-payload enum of this image with a tag to carry and
    /// whose printed result lowers to at most four registers. A
    /// specialization, thunk or closure may not follow the signature it
    /// prints, and an async function hands its error to a resume function
    /// under rules this does not model: each is unproven, not indirect.
    static func provesDirectTypedErrorCarrier(
        _ function: DisassembledFunction, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex
    ) -> Bool {
        guard function.source == .symbol, function.objcMethod == nil,
              let signature = function.analysisName.flatMap(DisassembledFunction.splitSignature),
              signature.isThrowing, !signature.isAsync,
              let errorType = signature.thrownType,
              isPlainDeclarationHead(signature.head),
              // One case is zero-sized: no register holds it.
              enumCaseIndex.isNoPayloadEnum(errorType), !enumCaseIndex.isResilient(errorType)
        else { return false }
        return resultIsProvenDirect(signature.result, fieldMaps: fieldMaps,
                                    enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex)
    }

    /// Whether a printed result type is proven returned in registers: a
    /// type `SwiftLowering` places there, a struct this image lays out in
    /// full in at most four, or a tuple of at most four one-register
    /// scalars. A generic parameter is returned by address, and its letter
    /// is no type name even where a map is keyed by the same letter.
    static func resultIsProvenDirect(
        _ result: String, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex
    ) -> Bool {
        guard !containsGenericParameterToken(result) else { return false }
        if SwiftLowering.of(result, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex).isDirect {
            return true
        }
        if SwiftLowering.directAggregateRegisters(
            of: result, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) != nil {
            return true
        }
        // A tuple of scalars. An element that is not one whole register
        // (a String's two words, a nested tuple) is not counted, so
        // anything else between the parentheses declines.
        guard result.hasPrefix("("), result.hasSuffix(")") else { return false }
        let elements = DisassembledFunction.splitTopLevelArguments(result.dropFirst().dropLast())
        // Four registers is the direct result budget; each scalar takes one.
        let directResultRegisterBudget = 4
        var registers = 0
        for element in elements {
            // A label names the element and is no part of its type.
            var type = Substring(element)
            if let colon = type.range(of: ": "),
               type[..<colon.lowerBound].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) {
                type = type[colon.upperBound...]
            }
            switch SwiftLowering.of(String(type), enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
            case .zeroSized: continue
            case .oneInteger, .oneFloat: registers += 1
            case .direct, .unknown: return false
            }
        }
        return registers <= directResultRegisterBudget
    }

    /// Whether a signature's head is a declaration's own dotted name and
    /// argument list, with nothing before it: no specialization clause,
    /// thunk or closure prefix, whose entry may differ from the signature
    /// printed after it.
    static func isPlainDeclarationHead(_ head: String) -> Bool {
        guard let arguments = DisassembledFunction.outermostArgumentListRange(of: head),
              arguments.lowerBound > head.startIndex, arguments.upperBound < head.endIndex,
              head.index(after: arguments.upperBound) == head.endIndex
        else { return false }
        var name = withoutPrivateDiscriminators(String(head[..<head.index(before: arguments.lowerBound)]))
            .trimmingCharacters(in: .whitespaces)
        if name.hasPrefix("static ") { name.removeFirst("static ".count) }
        // A generic function's parameter clause is not part of its name.
        if name.hasSuffix(">"), let open = name.firstIndex(of: "<") { name = String(name[..<open]) }
        return name.contains(".") && name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }
    }

    /// A field map for a demangled type name.
    /// A qualified type name requires its own descriptor's map; simple keys
    /// serve genuinely unqualified names.
    private static func namedFieldMap(_ typeName: String, in fieldMaps: [String: FieldMap]) -> FieldMap? {
        fieldMaps[typeName]
    }

    enum ScalarParameterClass: Equatable {
        case integer, floating
        /// A struct passed in registers of both banks (`SwiftLowering.
        /// aggregateRegisters`): one argument, rendered `?`.
        case aggregate(integers: Int, floats: Int)
    }

    /// The register class of a demangled parameter, or nil when it isn't provably
    /// a single-register scalar. Deliberately an under-approximation: an unlisted
    /// type (a class reference is single-register too, but unidentifiable by name)
    /// blocks seeding, trading missed parameters for never mislabeling one.
    private static func scalarParameterClass(
        _ parameter: String, enumCaseIndex: EnumCaseIndex = EnumCaseIndex(),
        classTypeIndex: ClassTypeIndex = ClassTypeIndex()
    ) -> ScalarParameterClass? {
        // Demangled Swift signatures list bare types with no argument labels, but
        // tolerate a `label: Type` form defensively by taking the type.
        var type = parameter
        if let colon = type.range(of: ": ", options: .backwards) {
            type = String(type[colon.upperBound...])
        }
        type = withoutOwnership(type)
        // The one classification of how a value travels (`SwiftLowering`),
        // which a result's register also follows: a one-pointer collection
        // (`[Int]`, a Dictionary, a Set), `any Error` and `AnyObject` are one
        // integer register too, and seeded so: `afterArray(_ xs: [Int], _ i:
        // Int)` read `return ?` for `i &* 11`.
        switch SwiftLowering.of(type, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
        case .oneInteger: return .integer
        case .oneFloat: return .floating
        default: break
        }
        // An imported C enum or option set the image proves an integer.
        if enumCaseIndex.isImportedInteger(type) { return .integer }
        return nil
    }

    /// A single-register pointer type (nil-representable as 0): the whole
    /// type, not one that only starts with its spelling.
    /// `UnsafePointer<Int>.Type` is a thin metatype in no register, and read
    /// as a pointer it took x0 from the formal after it.
    static func isSingleRegisterPointer(_ type: String) -> Bool {
        ["Swift.OpaquePointer", "Swift.UnsafeRawPointer", "Swift.UnsafeMutableRawPointer"]
            .contains(type)
            || SwiftLowering.isWhole(type, generic: "Swift.UnsafePointer")
            || SwiftLowering.isWhole(type, generic: "Swift.UnsafeMutablePointer")
    }

    /// A callee named by a bare C identifier: no Swift signature, no
    /// Objective-C send, and not a name this tool gives an in-image body
    /// (`sub_…`, an outliner fragment). Nothing in such a name bounds its
    /// parameters. Some families are left out because their arity is known
    /// even where no table holds it yet: an Itanium-mangled C++ name
    /// (`_Z1gi` is `g(int)`), a name reserved to the implementation
    /// (`__memset_chk(dest, c, len, destlen)`, `__cxa_begin_catch`), and
    /// the Swift and Objective-C runtimes' entry points, whose ABI their
    /// headers fix (`swift_setAtWritableKeyPath(root, keyPath, value)`,
    /// `objc_setProperty_nonatomic_copy(self, _cmd, value, offset)`).
    static func isUndeclaredCSymbol(_ callee: String) -> Bool {
        func isLetter(_ byte: UInt8) -> Bool { (byte | 0x20) >= 0x61 && (byte | 0x20) <= 0x7a }
        guard let first = callee.utf8.first, first == UInt8(ascii: "_") || isLetter(first),
              callee.utf8.allSatisfy({ byte in
                  byte == UInt8(ascii: "_") || byte == UInt8(ascii: "$") || isLetter(byte)
                      || (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9"))
              })
        else { return false }
        return !["objc_", "sub_", "OUTLINED_FUNCTION", "_Z", "__", "swift_", "_swift_"]
            .contains { callee.hasPrefix($0) }
    }

    /// The declared type of the stored field that is exactly the eight
    /// bytes at `offset` of a type laid out by `map`, when it is a plain
    /// nominal name (`Module.Engine`, or an Optional of one, whose payload a
    /// call only reaches once it is non-nil). Nil for a generic, function,
    /// existential or composed type, and for any offset no single field
    /// covers exactly.
    static func declaredClassOfField(at offset: Int, in map: FieldMap?) -> String? {
        guard let map, case .success(.whole(let name, _)) = map.lookup(offset: offset, bytes: 8),
              let type = map.fieldTypeNames[name]
        else { return nil }
        return plainNominalName(type)
    }

    /// `type` when it is a plain qualified nominal name, or an Optional of
    /// one (unwrapped); nil for anything generic, functional, existential,
    /// composed or unqualified.
    /// Parameter `index`'s type as the function's signature prints it, the
    /// numbering the entry convention seeds `.argument(index)` with.
    static func printedParameterType(of function: DisassembledFunction, at index: Int) -> String? {
        guard let name = function.layoutName, let split = DisassembledFunction.splitSignature(name),
              let range = DisassembledFunction.outermostArgumentListRange(of: split.head)
        else { return nil }
        let parameters = DisassembledFunction.splitTopLevelArguments(split.head[range])
        return parameters.indices.contains(index) ? parameterType(parameters[index]) : nil
    }

    static func plainNominalName(_ type: String) -> String? {
        var type = type
        let optional = "Swift.Optional<"
        if type.hasPrefix(optional), type.hasSuffix(">") { type = String(type.dropFirst(optional.count).dropLast()) }
        guard !type.isEmpty, type.contains("."),
              !type.contains(where: { "<>()[]&:, ?!".contains($0) })
        else { return nil }
        return type
    }

    /// The entry convention of a partial-apply forwarder: its ordinary
    /// formals, with x20 the closure context. Only a synchronous forwarder
    /// whose formals are plain scalars: an async one takes an async context
    /// as well, a generic one's context carries metadata, and a formal
    /// passed as a struct's fields has no place in this convention.
    static func closureContextEntry(
        _ ordinary: MethodEntryConvention?, isForwarder: Bool, isAsync: Bool, takesNoFormals: Bool = false
    ) -> MethodEntryConvention? {
        // A closure of no parameters has no ordinary convention at all
        // (nothing to seed), and its context is still in x20.
        if isForwarder, !isAsync, ordinary == nil, takesNoFormals {
            return .swiftInstance(scalarArguments: [:])
        }
        guard isForwarder, !isAsync,
              case .swiftFunction(let scalars, let metadata, let tables, let existentials, let fields)? = ordinary,
              metadata.isEmpty, tables.isEmpty, fields.isEmpty
        else { return ordinary }
        return .swiftInstance(scalarArguments: scalars, existentialTables: existentials)
    }

    /// The class whose metadata a `static`/`class` method receives in x20,
    /// by simple name: the method's own demangled signature says `static`
    /// and its type is a class by metadata. A struct's or enum's metatype is
    /// thin and takes no register.
    static func classMetatypeSelfType(of function: DisassembledFunction, classTypeIndex: ClassTypeIndex) -> String? {
        guard isSwiftMangled(function.symbol), let name = function.analysisName,
              DisassembledFunction.signatureKnown(displayName: name, objcSignature: nil)
        else { return nil }
        // An allocating initializer is entered with the metatype too
        // (SILGenConstructor allocates from it, then calls the initializing
        // entry). Only a plain one: the result is the class itself.
        if let allocated = qualifiedAllocatedType(name) {
            guard classTypeIndex.isClass(allocated) else { return nil }
            return allocated.split(separator: ".").last.map(String.init)
        }
        guard name.hasPrefix("static ") else { return nil }
        let member = String(name.dropFirst("static ".count))
        guard let qualified = qualifiedSelfTypeFromDemangledName(member), classTypeIndex.isClass(qualified)
        else { return nil }
        return selfTypeFromDemangledName(member)
    }

    /// `Self`: the spelling of the class metadata a `static` method or an
    /// allocating initializer holds in x20.
    static let dynamicSelfTypeName = "Self"

    /// Whether an entry convention seeds x20 with class metadata.
    static func holdsClassMetatype(_ entry: MethodEntryConvention?) -> Bool {
        if case .swiftValueInstance(let seeds)? = entry { return seeds["x20"] == .selfIsaSnapshot }
        return false
    }

    /// The entry convention of a class method: its ordinary formals, with
    /// x20 the class metadata, the word an instance holds at offset 0, so a
    /// load through it is a vtable slot. Only a method whose formals are
    /// plain scalars; `seeded` says whether it applied. An async method has
    /// no ordinary convention to start from and is left as it was.
    static func classMetatypeEntry(
        _ ordinary: MethodEntryConvention?, selfType: String?, takesNoFormals: Bool = false
    ) -> (entry: MethodEntryConvention?, seeded: Bool) {
        // A method of no parameters has no ordinary convention at all
        // (nothing to seed), and the metatype is still in x20.
        if selfType != nil, ordinary == nil, takesNoFormals {
            return (.swiftValueInstance(seededRegisters: ["x20": .selfIsaSnapshot]), true)
        }
        guard selfType != nil,
              case .swiftFunction(let scalars, let metadata, let tables, let existentials, let fields)? = ordinary,
              metadata.isEmpty, tables.isEmpty, existentials.isEmpty, fields.isEmpty
        else { return (ordinary, false) }
        var seeds = scalars.mapValues { AbstractValue.argument($0) }
        seeds["x20"] = .selfIsaSnapshot
        return (.swiftValueInstance(seededRegisters: seeds), true)
    }

    /// The entry convention of a `merged` function. LLVM's function merging
    /// keeps one body for functions that differ only in constants and
    /// appends a parameter for each difference, so the body has more inputs
    /// than the signature its name prints: `merged closure #1 (Int, Int) ->
    /// Int` read the constant in x2, and unseeded it was `?`.
    ///
    /// The appended words are named by position, after the formals, as the
    /// thunks' calls pass them. Only where the count is the body's own
    /// proof (the registers it reads before writing) and every formal is
    /// one general register in order, so the next register is the first
    /// appended word: with a float, a struct or a generic formal the order
    /// of the appended words among the banks is not known here. Never an
    /// async function or funclet: x0 of a resume funclet is the awaited
    /// result, not an input.
    static func mergedInputEntry(
        _ ordinary: MethodEntryConvention?, name: String, formals: Int?, provenArgumentCount: Int, isAsync: Bool = false
    ) -> MethodEntryConvention? {
        guard name.hasPrefix("merged "), !isAsync, let formals,
              provenArgumentCount > formals, provenArgumentCount <= generalArgumentRegisterCount
        else { return ordinary }
        let positional = Dictionary(uniqueKeysWithValues: (0 ..< formals).map { ("x\($0)", $0) })
        switch ordinary {
        case nil where formals == 0: break
        case .swiftFunction(let scalars, let metadata, let tables, let existentials, let fields)?
            where scalars == positional && metadata.isEmpty && tables.isEmpty && existentials.isEmpty && fields.isEmpty:
            break
        default: return ordinary
        }
        return .swiftFunction(scalarArguments: Dictionary(uniqueKeysWithValues:
            (0 ..< provenArgumentCount).map { ("x\($0)", $0) }))
    }

    /// x0 to x7.
    static let generalArgumentRegisterCount = 8

    /// How many formals the function's own signature prints, where it
    /// parses.
    static func formalCount(of function: DisassembledFunction) -> Int? {
        guard isSwiftMangled(function.symbol), let name = function.layoutName,
              let split = DisassembledFunction.splitSignature(name),
              let list = DisassembledFunction.outermostArgumentListRange(of: split.head)
        else { return nil }
        return DisassembledFunction.splitTopLevelArguments(split.head[list]).count
    }

    /// The two lanes of a value selected on one typed-throwing call's
    /// flag: what it is where the call at `site` threw and where it
    /// returned. Nil for anything but a select whose condition is that
    /// flag against zero.
    static func typedOutcomeLanes(
        _ value: AbstractValue
    ) -> (site: UInt64, threw: AbstractValue, returned: AbstractValue)? {
        guard case .select(.binary(let op, let lhs, let rhs), let whenTrue, let whenFalse) = value else { return nil }
        let site: UInt64
        switch (lhs, rhs) {
        case (.callThrew(let flagged), .immediate(0)), (.immediate(0), .callThrew(let flagged)): site = flagged
        default: return nil
        }
        switch op {
        case .notEqual: return (site, whenTrue, whenFalse)
        case .equal: return (site, whenFalse, whenTrue)
        default: return nil
        }
    }

    /// Whether a value is, or is built from, a typed-throwing call's flag.
    static func mentionsTypedFlag(_ value: AbstractValue) -> Bool {
        switch value {
        case .callThrew: true
        case .loadedFrom(let base, _): mentionsTypedFlag(base)
        case .unary(_, let operand): mentionsTypedFlag(operand)
        case .binary(_, let lhs, let rhs): mentionsTypedFlag(lhs) || mentionsTypedFlag(rhs)
        case .select(let condition, let whenTrue, let whenFalse):
            mentionsTypedFlag(condition) || mentionsTypedFlag(whenTrue) || mentionsTypedFlag(whenFalse)
        case .aggregate(let parts): parts.contains(where: mentionsTypedFlag)
        default: false
        }
    }

    /// Whether an exit's x21 is non-zero exactly where the typed-throwing
    /// call at `site` threw: that call's flag untouched, or a select on it
    /// that keeps or sets a non-zero where it threw and keeps or sets
    /// zero where it returned (`csel x21, x21, x8, eq` with x8 = 1).
    static func isTypedOutcomeFlag(_ value: AbstractValue, ofCallAt site: UInt64) -> Bool {
        if value == .callThrew(site) { return true }
        guard let lanes = typedOutcomeLanes(value), lanes.site == site else { return false }
        let threw: Bool
        switch lanes.threw {
        case .immediate(let flag): threw = flag != 0
        default: threw = lanes.threw == .callThrew(site)
        }
        return threw && (lanes.returned == .immediate(0) || lanes.returned == .callThrew(site))
    }

    /// Whether a value is the x0 the call at `site` returned, whole: that
    /// register, or its low bits where every tag of the no-payload enum
    /// `errorType` fits in them (`and x9, x0, #0xff` re-extends the byte
    /// an error travels as). A narrower mask can turn one case into
    /// another, which is a different error.
    static func isWholeTypedError(
        _ value: AbstractValue, ofCallAt site: UInt64, errorType: String, enumCaseIndex: EnumCaseIndex
    ) -> Bool {
        if value == .callResult(site) { return true }
        guard case .binary(.bitAnd, let lhs, let rhs) = value else { return false }
        let mask: UInt64
        switch (lhs, rhs) {
        case (.callResult(site), .immediate(let bits)), (.immediate(let bits), .callResult(site)): mask = bits
        default: return false
        }
        // A run of low ones: 2^k - 1.
        guard mask != 0, mask & (mask &+ 1) == 0 else { return false }
        return enumCaseIndex.tagsFit(errorType, unsignedBits: UInt64.bitWidth - mask.leadingZeroBitCount)
    }

    /// `error == nil` or `error != nil` of one call's error token.
    static func isCallErrorTest(_ condition: AbstractValue) -> Bool {
        guard case .binary(let op, let lhs, let rhs) = condition, op == .equal || op == .notEqual else { return false }
        switch (lhs, rhs) {
        case (.callError, .immediate(0)), (.immediate(0), .callError): return true
        default: return false
        }
    }

    /// Where a witness call's general registers hold Self's metadata
    /// directly followed by a witness table: the index of the metadata.
    /// The subject's own metadata, not another parameter's, and with its
    /// table, not alone.
    static func trailingWitnessPair(in values: [AbstractValue], subject: String) -> Int? {
        values.indices.dropLast().first { index in
            guard values[index] == .genericMetadata(subject),
                  case .genericWitnessTable = values[index + 1] else { return false }
            return true
        }
    }

    /// The argument a class-bound existential's witness call is named
    /// for (`… witness for arg2` gives 2), and whether its name proves
    /// that it takes no formal: a getter named by shape, or a requirement
    /// named with an empty parameter list.
    static func existentialWitnessSubject(_ callee: String) -> (argument: Int, takesNoMore: Bool)? {
        guard let marker = callee.range(of: " witness for arg", options: .backwards),
              let argument = Int(callee[marker.upperBound...]) else { return nil }
        let head = callee[..<marker.lowerBound]
        return (argument, head.hasSuffix("(getter)") || head.hasSuffix("()"))
    }

    /// The generic parameter and requirement kind in a witness call named
    /// by shape alone: `M.P requirement 0 (method) witness for B` gives
    /// (B, method). Nil for a witness named by its requirement, a value
    /// witness, and a witness for an argument (an existential's).
    static func genericShapeWitness(_ callee: String) -> (subject: String, kind: String)? {
        // Every call's name comes through here, so the common miss is
        // decided on the last few bytes, with no regular expression: the
        // name must end `) witness for <one capital><digits>`.
        let bytes = callee.utf8
        var end = bytes.endIndex
        while end > bytes.startIndex, (48 ... 57).contains(bytes[bytes.index(before: end)]) { end = bytes.index(before: end) }
        guard end > bytes.startIndex, (65 ... 90).contains(bytes[bytes.index(before: end)]) else { return nil }
        let subjectStart = bytes.index(before: end)
        let marker = ") witness for "
        guard let markerStart = bytes.index(subjectStart, offsetBy: -marker.utf8.count, limitedBy: bytes.startIndex),
              bytes[markerStart ..< subjectStart].elementsEqual(marker.utf8)
        else { return nil }
        // `<protocol> requirement <index> (<kind>`.
        let head = callee[..<markerStart]
        guard let open = head.lastIndex(of: "("), open > head.startIndex else { return nil }
        let kind = head[head.index(after: open)...]
        let before = head[..<open]
        guard !kind.isEmpty, kind.allSatisfy({ $0.isLowercase && $0.isASCII }), before.hasSuffix(" "),
              let requirement = before.range(of: " requirement ", options: .backwards),
              requirement.lowerBound > before.startIndex
        else { return nil }
        let index = before[requirement.upperBound...].dropLast()
        guard !index.isEmpty, index.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return (String(callee[subjectStart...]), String(kind))
    }

    /// The spelling of the error a throwing call left: `error` where the
    /// function has one such call, and numbered in address order where it
    /// has several (`error1`, `error2`), because a flat listing puts two
    /// catch blocks side by side with nothing between them to say whose
    /// error each holds.
    static func callErrorName(_ site: UInt64, among sites: Set<UInt64>) -> String {
        guard sites.count > 1, let index = sites.sorted().firstIndex(of: site) else {
            return sites.contains(site) ? "error" : "?"
        }
        return "error\(index + 1)"
    }

    /// Whether the function's own signature is `() -> …`: it parses, and
    /// its parameter list is empty.
    static func takesNoFormals(_ function: DisassembledFunction) -> Bool {
        formalCount(of: function) == 0
    }

    /// x19 to x28: the registers a callee hands back as it found them.
    static let calleeSavedCopyRegisters: Set<String> = Set((19...28).map { "x\($0)" })

    /// A partial-apply forwarder, by its own mangled name: the thunk a
    /// closure value's code word points at, which takes the closure's
    /// context in x20. A merged one is the body its originals tail-call
    /// with x20 untouched, so the context is still there.
    static func isPartialApplyForwarder(_ function: DisassembledFunction) -> Bool {
        isPartialApplyForwarderName(function.analysisName ?? "")
    }

    static func isPartialApplyForwarderName(_ name: String) -> Bool {
        let forwarder = "partial apply forwarder for "
        return name.hasPrefix(forwarder) || name.hasPrefix("merged " + forwarder)
    }

    private func enrichCallArguments(
        in function: DisassembledFunction,
        cfg: FunctionCFG,
        resolver: ReferenceResolver,
        swiftTargets: Set<UInt64>,
        entry: MethodEntryConvention?,
        entryHasResultBuffer: Bool,
        fieldMap: FieldMap?,
        objcFieldSyntax: Bool,
        selfTypeName: String? = nil,
        vtableIndex: VTableIndex = VTableIndex(),
        argumentFieldMaps: [Int: FieldMap] = [:],
        classArgumentFieldMaps: [Int: FieldMap] = [:],
        classArgumentTypes: [Int: String] = [:],
        enumCaseIndex: EnumCaseIndex = EnumCaseIndex(),
        payloadEnumIndex: PayloadEnumCaseIndex = PayloadEnumCaseIndex(),
        argumentEnumTypes: [Int: String] = [:],
        boolArguments: Set<Int> = [],
        classTypeIndex: ClassTypeIndex = ClassTypeIndex(),
        indirectResultUse: IndirectResultUse = .unknown,
        typeFieldMaps: [String: FieldMap] = [:],
        calleeConventions: [UInt64: CalleeResultConvention] = [:],
        asyncContextSlots: [Int: AbstractValue] = [:],
        asyncSuspensions: [UInt64: AsyncSuspensionNote] = [:],
        asyncIndex: AsyncFuncletIndex = .empty,
        goFunctions: GoFunctionTable? = nil,
        objcIndex: ObjCMetadataIndex? = nil,
        registerSummaries: [UInt64: CalleeRegisterFacts] = [:],
        selfMembers: SelfMemberCache = SelfMemberCache(),
        callResultBanks: CallResultBankCache = CallResultBankCache(),
        inlinedPrefixes: [UInt64: [Instruction]] = [:],
        callerProvenResult: SwiftReturnRegister? = nil
    ) -> DisassembledFunction {
        // Floating-point signature info: which arguments are float, and whether
        // the function's float type is double-precision — so a literal operand
        // in a float-valued expression renders as a decimal, not IEEE bits.
        let floatInfo = Self.swiftFloatArgumentInfo(of: function)
        // Per-argument recovered types (Phase-1 lattice), computed once from the
        // signature. The typed source the boolean path consults to decide whether
        // an unsigned machine comparison reads as a signed range check.
        let argumentTypes = TypeInference.argumentTypes(of: function, classTypeIndex: classTypeIndex)

        // Whether x20 on entry is class metadata, not an instance
        // (`classMetatypeEntry`): the isa-shaped value there is the entry's
        // own metatype, where in an instance method it is a load.
        let entryHoldsClassMetatype = Self.holdsClassMetatype(entry)

        /// A source-level field path for this method convention.
        func fieldPath(_ name: String) -> String {
            objcFieldSyntax ? "self->\(name)" : "self.\(name)"
        }

        /// Part of a field: its member when the field is an imported C struct
        /// whose own field record in the image names those bytes (`stamp:
        /// timespec` at +8 is `stamp.tv_nsec`), else its byte range
        /// (`name[8..<16]`). A C struct's layout is the C ABI's, which the
        /// record states; a Swift struct's part keeps its range.
        /// `owner` is the map `name`'s last component is a field of: self's
        /// at the top, which resolves the field's symbolic type reference
        /// (`fieldTypeNames`); a member's own C struct's below.
        func memberPath(
            _ name: String, type: String?, subOffset: Int, bytes: Int,
            field: String? = nil, owner: FieldMap? = nil
        ) -> String {
            let fieldName = field ?? name
            let resolved = type.map { FieldMap.printableTypeName(
                mangled: $0, resolved: (owner ?? fieldMap)?.fieldTypeNames[fieldName]) }
            if let resolved, resolved.hasPrefix("__C."), let map = typeFieldMaps[resolved],
               case .success(let hit) = map.lookup(offset: subOffset, bytes: max(bytes, 1)) {
                switch hit {
                case .whole(let member, _):
                    return "\(name).\(member)"
                case .part(let member, let memberType, let inner, let innerBytes):
                    return memberPath("\(name).\(member)", type: memberType, subOffset: inner, bytes: innerBytes,
                                      field: member, owner: map)
                case .spans:
                    break
                }
            }
            return "\(name)[\(subOffset)..<\(subOffset + bytes)]"
        }

        /// Render a by-value struct argument's field — `arg1.y` — from the
        /// parameter's own field map, falling back to a byte offset.
        func argumentFieldName(argument: Int, offset: Int) -> String {
            // A by-value struct's register that is one scalar, however many
            // wrappers down: `arg0.i.n`.
            if let map = argumentFieldMaps[argument],
               let field = map.fields.first(where: { $0.offset == offset }),
               let path = SwiftLowering.scalarFieldPath(
                in: map, offset: offset, bytes: field.bytes, fieldMaps: typeFieldMaps,
                enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex), path.count > 1 {
                return "arg\(argument).\(path.joined(separator: "."))"
            }
            if case .success(let hit)? = (argumentFieldMaps[argument] ?? classArgumentFieldMaps[argument])?
                .lookup(offset: offset, bytes: 1) {
                switch hit {
                case .whole(let name, _), .part(let name, _, _, _):
                    return "arg\(argument).\(name)"
                case .spans:
                    break
                }
            }
            return "arg\(argument)[0x\(String(offset, radix: 16))]"
        }

        /// Resolve a vtable-dispatch byte offset to the method `self`'s class
        /// calls there — the demangled name of its implementation. Nil when
        /// `self`'s type is unknown or the slot is an inherited (superclass) one
        /// this class's descriptor doesn't list.
        func resolveVTableMethod(_ offset: Int) -> String? {
            guard let selfTypeName,
                  let address = vtableIndex.methodAddress(type: selfTypeName, offset: offset)
            else { return nil }
            // The slot is self's own, so the name must be: at a folded address
            // `name(at:)` may be another class's symbol for the same bytes.
            return selfMembers.name(at: address, ownedBy: selfTypeName, resolver: resolver)
        }

        /// `self`'s own getters/setters, keyed by resolved method name, so a
        /// vtable dispatch to one renders as `self.property` (or `self.property =`)
        /// instead of `Type.property.getter(…)` with stale argument registers.
        let selfAccessors: [String: (property: String, isGetter: Bool)] = {
            guard let selfTypeName else { return [:] }
            return selfMembers.accessors(of: selfTypeName) {
                var map: [String: (property: String, isGetter: Bool)] = [:]
                for address in vtableIndex.methodAddresses(type: selfTypeName) {
                    guard let name = selfMembers.name(at: address, ownedBy: selfTypeName, resolver: resolver),
                          Self.namingItsProperty(name, ownedBy: selfTypeName) == name,
                          let access = DisassembledFunction.swiftAccessorProperty(name)
                    else { continue }
                    map[name] = access
                }
                return map
            }
        }()

        func fieldInfo(at offset: Int, bytes: Int) -> (names: [String], type: String?)? {
            guard let fieldMap else { return nil }
            switch fieldMap.lookup(offset: offset, bytes: max(bytes, 1)) {
            case .success(.whole(let name, let type)):
                Probe.record(.fieldNamed, [
                    "type": .name(fieldMap.typeName), "offset": .int(offset), "bytes": .int(bytes),
                    "field": .name(name), "fieldType": .name(type ?? "?"), "coverage": .label("whole"),
                ])
                return ([name], type)
            case .success(.part(let name, let type, _, _)):
                Probe.record(.fieldNamed, [
                    "type": .name(fieldMap.typeName), "offset": .int(offset), "bytes": .int(bytes),
                    "field": .name(name), "fieldType": .name(type ?? "?"), "coverage": .label("part"),
                ])
                return ([name], type)
            case .success(.spans(let names)):
                Probe.record(.fieldNamed, [
                    "type": .name(fieldMap.typeName), "offset": .int(offset), "bytes": .int(bytes),
                    "field": .name(names.joined(separator: "+")), "coverage": .label("spans"),
                ])
                return (names, nil)
            case .failure(let failure):
                Probe.record(.fieldUnnamed, [
                    "type": .name(fieldMap.typeName), "offset": .int(offset), "bytes": .int(bytes),
                    "reason": .label(Self.fieldFailureLabel(failure)),
                ])
                return nil
            }
        }

        /// A field name for an offset, or nil when it cannot be named honestly.
        func fieldName(at offset: Int, bytes: Int) -> String? {
            guard let names = fieldInfo(at: offset, bytes: bytes)?.names else { return nil }
            return names.count == 1 ? names[0] : "{\(names.joined(separator: ", "))}"
        }

        // A `.loaded` value only means something when we can name what lives at
        // the address; any other load is unnamed data. Sanitize recursively now
        // that arithmetic expressions can contain loaded values.
        func sanitizeValue(_ value: AbstractValue) -> AbstractValue {
            switch value {
            case .loadedBits(let address, let bytes):
                guard [2, 4].contains(bytes),
                      let pattern = resolver.literalBits(at: address, bytes: bytes)
                else { return .unknown }
                return .immediate(pattern)
            case .loaded(let address) where resolver.loadedName(at: address) == nil:
                // A load from the read-only literal pool is the constant itself
                // (the compiler's lowering of a non-encodable immediate); any
                // other unnamed load is unknown.
                if let word = resolver.literalWord(at: address) { return .immediate(word) }
                return .unknown
            case .asyncContext, .asyncCalleeContext, .asyncResumeParent, .asyncContextSlot:
                // Async plumbing: the context pointer, the continuation, and an
                // unproven context slot are not source values.
                return .unknown
            case .callThrew:
                // A typed call's x21 flag is no value: only the forwarding
                // exit reads it, from the tracer's own facts.
                return .unknown
            case .selfIsaSnapshot where entryHoldsClassMetatype:
                // The class metadata a `static` method or an allocating
                // initializer was entered with: `Self`, a value.
                return value
            case .loadedThrough, .loadedFrom, .selfIsaSnapshot, .genericWitnessTable, .existentialWitnessTable:
                // A word read through a loaded pointer: named only as a call
                // target (`indirectCallTarget`), unknown as a value. So is an
                // isa kept across a call.
                return .unknown
            case .binary(let op, let lhs, let rhs):
                let lhs = sanitizeValue(lhs)
                let rhs = sanitizeValue(rhs)
                guard lhs != .unknown, rhs != .unknown else { return .unknown }
                return .binary(op, lhs, rhs)
            case .unary(let op, let operand):
                let operand = sanitizeValue(operand)
                return operand == .unknown ? .unknown : .unary(op, operand)
            case .select(let condition, let whenTrue, let whenFalse):
                let c = sanitizeValue(condition)
                let t = sanitizeValue(whenTrue)
                let f = sanitizeValue(whenFalse)
                guard c != .unknown, t != .unknown, f != .unknown else { return .unknown }
                return .select(condition: c, whenTrue: t, whenFalse: f)
            case .aggregate(let values):
                // A String slot's call result keeps its second word.
                let values = values.map { value -> AbstractValue in
                    if case .callResultHigh = value { return value }
                    return sanitizeValue(value)
                }
                return values.allSatisfy({ $0 != .unknown }) ? .aggregate(values) : .unknown
            case .callResultHigh:
                // Alone, a String result's second word is no argument: in a
                // positional list it trims like any unknown.
                return .unknown
            default:
                return value
            }
        }

        /// Calls whose Swift result is not one register: x0 after one is a
        /// part of the result, never the whole call.
        /// Filled once the call sites are known: a call handed a frame buffer
        /// in x8 returns through memory, and its `.callResult` is that whole
        /// buffer.
        var multiWordResultSites = Set<UInt64>()
        // An aggregate ObjC result is not any one scalar register read from
        // the send. Keep separate from Swift's proven two-word results: an
        // HFA, opaque aggregate or indirect result cannot be reassembled by
        // merely finding x0 and x1 beside each other.
        var nonScalarObjCResultSites = Set<UInt64>()
        /// Sends whose result is two integer words, x0 and x1 each a member.
        var twoWordObjCResultSites = Set<UInt64>()
        /// Those of them whose members are doubles, in d0 and d1.
        var twoDoubleObjCResultSites = Set<UInt64>()
        /// A multi-word result's x0 and x1 passed on side by side are that
        /// whole value, one argument: `UTF8View.count.getter(String.utf8.getter(…))`.
        func collapsingMultiWordResults(_ values: [AbstractValue]) -> [AbstractValue] {
            var out: [AbstractValue] = []
            var index = 0
            while index < values.count {
                if index + 1 < values.count, case .callResult(let site) = values[index],
                   multiWordResultSites.contains(site), values[index + 1] == .callResultHigh(site) {
                    out.append(.aggregate([.callResult(site), .callResultHigh(site)]))
                    index += 2
                    continue
                }
                out.append(values[index])
                index += 1
            }
            return out
        }

        func sanitize(_ values: [AbstractValue]) -> [AbstractValue]? {
            ValueTracer.trimTrailingUnknown(collapsingMultiWordResults(values).map(sanitizeValue))
        }

        var tracer = ValueTracer(calleeConventions: calleeConventions, asyncContextSlots: asyncContextSlots,
                                 entryHasResultBuffer: entryHasResultBuffer)
        tracer.callFactsCache = callFactsCache
        tracer.entryFloatWidths = Self.entryFloatingWidths(entry, argumentTypes: argumentTypes,
            objcMethod: function.objcMethod, fieldMap: fieldMap, argumentFieldMaps: argumentFieldMaps)
        tracer.argumentObjectFields = classArgumentFieldMaps.mapValues(Self.wholeWordFieldWidths)
        tracer.inlinedPrefixes = inlinedPrefixes
        if let selfTypeName, let parameters = vtableIndex.valueGenericParameters(type: selfTypeName) {
            tracer.selfMetadataArguments = parameters
        }
        let typedErrorBufferRegister = Self.typedErrorBufferRegister(
            of: function, entry: entry, fieldMaps: typeFieldMaps, enumCaseIndex: enumCaseIndex)
        tracer.typedErrorBufferRegister = typedErrorBufferRegister
        // Only the mixed pair has a direct value for the return renderer.
        // Naming the two destinations does not prove any writes to them.
        let tupleResultBufferElement: Int?
        if case .swiftFunction? = entry, let name = function.layoutName {
            tupleResultBufferElement = Self.tupleResultBufferElement(name)
            tracer.tupleResultBufferElements = Self.hasTwoLeadingTupleResultBuffers(name)
                ? [0, 1] : tupleResultBufferElement.map { [$0] } ?? []
        } else {
            tupleResultBufferElement = nil
        }
        // The calls to a class's destroying destructor: an import by its
        // symbol, a callee of this image by its owner being a class here.
        // A value type's deinit has the same printed name and returns
        // nothing.
        tracer.classDeinitCallSites = Set(function.instructions.compactMap { insn -> UInt64? in
            guard insn.controlFlow == .call || insn.controlFlow == .branch,
                  let callee = DisassembledFunction.calleeName(of: insn),
                  DisassembledFunction.isDestroyingDeinit(callee)
            else { return nil }
            let imported = insn.branchTarget.flatMap { resolver.importedFunction(at: $0) }?.rawSymbol
            return Self.reachesClassDeinit(callee: callee, importedSymbol: imported, classTypeIndex: classTypeIndex)
                ? insn.address : nil
        })
        tracer.callResultBank = { callee in
            Self.callResultBank(of: callee, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, fieldMaps: typeFieldMaps, cache: callResultBanks)
        }
        if let method = function.objcMethod, entry?.isObjectiveCInitializer == true, !method.isClassMethod,
           let classObjects = objcIndex?.classObjectNames,
           let ownerAddress = Self.uniqueObjCClassObject(named: method.className, in: classObjects),
           let result = ObjCArgumentABI.returnType(encoding: method.typeEncoding),
           result == "@" || result.hasPrefix("@\"") {
            let selectors = resolver.selectors.bySelref
            let searchSlots = resolver.objCSuperReferenceSlots(to: ownerAddress)
            tracer.objcInitializerSelectors = selectors
            if let engine = CapstoneEngine() {
                var nullaryStubs = [UInt64: Bool]()
                for instruction in function.instructions where instruction.controlFlow == .call {
                    guard let target = instruction.branchTarget else { continue }
                    let valid = nullaryStubs[target] ?? resolver.isProvenNullaryObjCStub(at: target, engine: engine)
                    nullaryStubs[target] = valid
                    if valid { tracer.objcProvenNullaryStubSites.insert(instruction.address) }
                }
            }
            tracer.provesObjCSuperInitializer = { selectorSlot, searchClass in
                guard let selector = selectors[selectorSlot], Self.isObjCInitFamily(selector)
                else { return false }
                switch searchClass {
                case .address(let address):
                    return address == ownerAddress
                case .loaded(let slot):
                    return searchSlots.contains(slot)
                default:
                    return false
                }
            }
        }
        let selectors = resolver.selectors.bySelref
        let method = function.objcMethod
        /// The selector of a send and the class its receiver is proven
        /// to be: `self`, or an ivar whose encoding names its class.
        @Sendable func provenSend(_ callee: String, _ site: CallSite)
            -> (selector: String, className: String, isClass: Bool)? {
            guard callee.hasPrefix("objc_msgSend") else { return nil }
            let selector: String?
            if let marker = callee.firstIndex(of: "$") { selector = String(callee[callee.index(after: marker)...]) }
            else if site.arguments.count > 1, case .loaded(let slot) = site.arguments[1] { selector = selectors[slot] }
            else { selector = nil }
            guard let selector, let receiver = site.arguments.first else { return nil }
            let receiverClass: (String, Bool)?
            if receiver == .selfPointer, let method { receiverClass = (method.className, method.isClassMethod) }
            else if objcFieldSyntax, case .selfFieldValue(let offset) = receiver, let fieldMap,
                    case .success(.whole(_, let encoding)) = fieldMap.lookup(offset: offset, bytes: 8),
                    encoding.hasPrefix("@\""), encoding.hasSuffix("\"") {
                let name = String(encoding.dropFirst(2).dropLast())
                receiverClass = !name.isEmpty && !name.contains("<") && !name.contains("\"") ? (name, false) : nil
            } else { receiverClass = nil }
            guard let (name, isClass) = receiverClass else { return nil }
            return (selector, name, isClass)
        }
        if let objcIndex {
            tracer.callReturnsVoid = { callee, site in
                guard let send = provenSend(callee, site) else { return false }
                return objcIndex.outgoingReturnsVoid(
                    selector: send.selector, className: send.className, isClassMethod: send.isClass)
            }
            tracer.callReturnsTwoDoubles = { callee, site in
                guard let send = provenSend(callee, site) else { return false }
                return objcIndex.outgoingReturnsTwoDoubles(
                    selector: send.selector, className: send.className, isClassMethod: send.isClass)
            }
            tracer.callReturnsTwoIntegerWords = { callee, site in
                guard let send = provenSend(callee, site) else { return false }
                return objcIndex.outgoingReturnsTwoIntegerWords(
                    selector: send.selector, className: send.className, isClassMethod: send.isClass)
            }
        }
        var callTargets: [UInt64: UInt64] = [:]
        /// Whether a call's arguments follow a signature: the one its
        /// target's symbol proves whole, or the printed one where that stands.
        func followsASignature(target: UInt64, callee: String) -> Bool {
            switch resolver.specializationClause(at: target, printedName: callee) {
            case .proven(let layout): layout.isComplete
            case .declined: false
            // A specialization that dropped its `self` keeps its formals'
            // registers but not the printed method's receiver: laid out as
            // that method, a call to `<Arg[1] = Dead> of Pair.none(Int)`
            // read `none(arg0, self.a, self.b)`. Its body bounds the call.
            // An ownership change of `self` drops nothing, and still
            // follows the printed signature.
            case .absent: Self.signatureSpecializationKeepsLayout(callee)
                && !Self.signatureSpecializationDropsAnArgument(callee)
            }
        }
        var unprovenTypedErrorSites = Set<UInt64>()
        // Symbol substitution is independent of whether the body admits a
        // register summary. Keep its proved layout even for an undecoded body.
        var specializedLayoutBySite: [UInt64: String] = [:]
        /// The name a call's arguments are laid out by: for a generic
        /// specialization its substituted signature, which says what the
        /// printed `A` is. `bump<Double>(d)` passes d in d0, and read from its
        /// printed `(A)` it rendered `bump(arg1)`, the Int then in x0.
        func layoutName(at address: UInt64, callee: String) -> String {
            if let thunk = witnessLayoutNames[address] { return thunk }
            if let setter = Self.setterLayoutName(callee, classTypeIndex: classTypeIndex) { return setter }
            if let specialized = specializedLayoutBySite[address] { return specialized }
            return callTargets[address].flatMap { resolver.specializedSignature(at: $0, printedName: callee) } ?? callee
        }
        /// A call through a protocol witness table, laid out as the
        /// requirement's dispatch thunk, which takes the same arguments:
        /// `self` in x20, the formals from x0, and the requirement's Self
        /// metadata and witness table after them.
        var witnessLayoutNames: [UInt64: String] = [:]
        // The GOT slots `adrp; ldr` pairs load the stack probe from, for a
        // `blr x16` the tracer cannot name before it runs, and the one
        // holding `swift_isaMask`'s address.
        do {
            let pairTracer = ValueTracer()
            for (index, insn) in function.instructions.enumerated().dropLast() {
                guard insn.detail?.id == AARCH64_INS_ADRP else { continue }
                let next = function.instructions[index + 1]
                guard let destination = next.detail?.operands.first?.operand.register?.key,
                      case .loaded(let slot)? = pairTracer.finalState(of: [insn, next])[destination]
                else { continue }
                switch resolver.loadedName(at: slot) {
                case "__chkstk_darwin": tracer.stackProbeSlots.insert(slot)
                case "swift_isaMask": tracer.isaMaskSlots.insert(slot)
                default: break
                }
            }
        }
        if let sites = registerSummaries[function.startAddress]?.provenAllocationSites, !sites.isEmpty {
            tracer.summaryProvenAllocations = Set(sites)
        }
        for insn in function.instructions where insn.controlFlow == .call || insn.controlFlow == .branch {
            guard let target = insn.branchTarget else { continue }
            // This proof is about the symbol, independent of whether a body
            // summary or any traced argument values are available.
            if let callee = DisassembledFunction.calleeName(of: insn) {
                switch resolver.specializedSignatureProof(at: target, printedName: callee) {
                case .signature(let specialized): specializedLayoutBySite[insn.address] = specialized
                case .unprovenDroppedTypedError: unprovenTypedErrorSites.insert(insn.address)
                case .unavailable: break
                }
            }
            guard registerSummaries[target] != nil else { continue }
            if let memory = registerSummaries[target]?.memoryEffect, case .literalStores = memory {
                tracer.calleeMemoryEffects[target] = memory
            }
            // A tail branch passes its arguments the same way a call does.
            callTargets[insn.address] = target
            if insn.controlFlow == .call, let summary = registerSummaries[target] {
                var unwritten: CalleeRegisterSummary.ResultRead = []
                if !summary.mayWriteResult { unwritten.insert(.x0) }
                if !summary.mayWriteFloatResult { unwritten.insert(.v0) }
                if !unwritten.isEmpty { tracer.calleeUnwrittenResults[target] = unwritten }
            }
            if insn.controlFlow == .call, let clobbered = registerSummaries[target]?.clobberedCalleeSaved,
               !clobbered.isEmpty {
                tracer.calleeClobbers[target] = clobbered
            }
            if registerSummaries[target]?.writesNoFields == true { tracer.fieldPreservingCallees.insert(target) }
            if insn.controlFlow == .call, let mask = registerSummaries[target]?.mayReadRegisters,
               mask != CalleeRegisterSummary.allRegisterBits {
                tracer.calleeReadRegisters[target] = mask
            }
            if insn.controlFlow == .call, registerSummaries[target]?.readsFramePointer == true {
                tracer.framePointerUsers.insert(target)
            }
            if insn.controlFlow == .call, let summary = registerSummaries[target],
               summary.callerFrameReach > 0 || !summary.frameReachPoints.isEmpty {
                tracer.callerFrameReach[target] = (summary.callerFrameReach, summary.frameReachPoints)
            }
            if let callee = DisassembledFunction.calleeName(of: insn),
               DisassembledFunction.knownArityNameMayHaveTwin(callee) {
                tracer.inImageCallTargets.insert(target)
            }
            if insn.controlFlow == .call, registerSummaries[target]?.readsContextRegister == true {
                tracer.contextRegisterUsers.insert(target)
            }
        }
        var analysis = tracer.analyze(function, entry: entry, cfg: cfg)
        /// The widths of the loads from each offset of `self`, and of the
        /// stores that leave their source register named as the field
        /// (`.selfFieldValue`), for naming the part of a field such a value
        /// is. A paired load gives each register its own word:
        /// `ldp x0, x1, [x20, #off]` over a String field read as the whole
        /// field in x0. A store is a value's start too: after `stp x2, x3,
        /// [x0, #0x8]` over a 16-byte `_s`, x2 holds `_s`'s first eight
        /// bytes, and with only loads counted it rendered `self->_s`.
        var selfFieldReadWidths = analysis.selfFieldAliasWidths
        for access in analysis.selfFieldAccesses.values where !access.isWrite && !access.isAddressOf {
            if let word = access.registerBytes {
                selfFieldReadWidths[access.offset, default: []].insert(word)
                selfFieldReadWidths[access.offset + word, default: []].insert(word)
            } else {
                selfFieldReadWidths[access.offset, default: []].insert(access.bytes)
            }
        }
        // An x8-indirect function's x0 at `ret` is whatever was last left there
        // (usually a stale argument), never its result. Both single-register
        // return paths below are gated on this so no fabricated `return arg0`
        // is printed for a function that returns through the caller's buffer.
        let returnsDirectly = !entryHasResultBuffer || indirectResultUse != .reads
        // Call sites whose indirect result is read back word by word, each bound
        // to one name (`let r0 = callee(args)`) so the call is spelled out once
        // and every field read is `r0.field`; rendering the call at each read
        // would show it executed once per field. Filled once the values that
        // will render are known (below); read by `renderValue`.
        var boundResultSites: [UInt64: String] = [:]
        /// Bound because its direct result is read in several places (as
        /// opposed to word by word): its `let` renders as the value would.
        var reusedResultSites = Set<UInt64>()
        /// The site whose `let` is being rendered, which spells itself out.
        var definingSite: UInt64?
        /// The multi-word call whose two words are being rendered together.
        var wholeResultSite: UInt64?
        // Rendering limits can discard an otherwise evaluable tracer value.
        // Count actual placeholder emissions, rather than scanning text where
        // '?' can also be a ternary operator or part of a string literal.
        let trackReturnRendering = Probe.isActive
        var unknownRenderCount = 0
        var completeReturnRendering: [UInt64: Bool] = [:]
        func unknownRenderedValue() -> String {
            if trackReturnRendering { unknownRenderCount += 1 }
            return "?"
        }
        // Naming an indirect target does not replay the earlier dataflow graph.
        // Keep the original machine transfers for exit-proof completeness.
        let originalIndirectExitTransfers = Set(function.instructions.compactMap { instruction -> UInt64? in
            instruction.controlFlow == .branch && instruction.branchTarget == nil
                && function.switchTargets[instruction.address] == nil ? instruction.address : nil
        })
        let originalARCContracts = Set(function.instructions.filter { $0.facts.arcIdentityContract }.map(\.address))
        let originalNonThrowingABIContracts = Set(function.instructions.filter { $0.facts.nonThrowingABIContract }.map(\.address))
        let originalNamedABIContracts = Set(function.instructions.filter { DisassembledFunction.hasNamedABIContract($0) }.map(\.address))
        let originalSwiftErrorBodyProofs = Set(function.instructions.filter { $0.facts.bodyPreservesSwiftError }.map(\.address))
        let originalProjectionBodyProofs = Set(function.instructions.filter { $0.facts.bodyProjectsBoxedExistential }.map(\.address))
        let resolvedControlFlow = annotateIndirectControlFlowTargets(
            in: function, targets: analysis.indirectControlFlowTargets,
            resolver: resolver, selfTypeName: selfTypeName, vtableIndex: vtableIndex,
            callArguments: analysis.callSites.mapValues(\.arguments),
            selfFieldClass: { offset in Self.declaredClassOfField(at: offset, in: fieldMap) },
            argumentClass: { classArgumentTypes[$0] },
            argumentFieldClass: { argument, offset in
                Self.declaredClassOfField(at: offset, in: classArgumentFieldMaps[argument])
            },
            argumentType: { argument in Self.printedParameterType(of: function, at: argument) }
        )
        let function = resolvedControlFlow.function
        // Resolving an external BR adds its successor address. BLR naming
        // changes no edge; notes and facts keep the existing graph valid.
        let cfg = resolvedControlFlow.changesCFG ? FunctionCFG(function) : cfg
        for insn in function.instructions {
            if let requirement = insn.facts.witnessRequirement {
                witnessLayoutNames[insn.address] = Self.dispatchThunkPrefix + requirement
            }
        }
        // A self dispatch resolved to its class's implementation takes that
        // body's parameters: an override keeps the signature, so the same
        // registers. A stripped binary names such an accessor by its kind
        // alone (`self.(unknown).getter`), and laid out positionally it read
        // whatever x0 held.
        for insn in function.instructions where insn.isSelfDispatch && (insn.controlFlow == .call || insn.controlFlow == .branch) {
            if let target = insn.branchTarget, registerSummaries[target] != nil, callTargets[insn.address] == nil {
                callTargets[insn.address] = target
            }
        }
        // A call or tail branch through a register whose value the trace
        // proved is an in-image function's address (`adrp x8; add x8; blr
        // x8`) has that function's body to bound its arguments, as a direct
        // `bl` to it does. Left out, `mov x0, #3; mov x1, #7; blr x8` to a
        // one-argument function read `one_arg(3, 7)`, and a `br x16` whose
        // x0 was unknown read `one_arg()`.
        for insn in function.instructions
        where (insn.controlFlow == .call || insn.controlFlow == .branch) && callTargets[insn.address] == nil
            && insn.detail?.operands.first?.operand.register != nil {
            // The target the trace resolved: carried on the instruction once
            // it is named, or still the register's proven value.
            let target: UInt64? = insn.branchTarget ?? {
                switch analysis.indirectControlFlowTargets[insn.address] {
                case .address(let address)?, .immediate(let address)?: address
                default: nil
                }
            }()
            if let target, registerSummaries[target] != nil { callTargets[insn.address] = target }
        }
        // Vtable targets become named only after the first trace. A newly
        // resolved setter must invalidate its result before downstream values
        // are recovered; rendering-time suppression leaves fabricated values
        // inside later expressions.
        // A value witness named through its table is resolved here too, and
        // `destroy` returns nothing: its x0 flowed into the next call.
        let resolvedVoidCalls = Set(function.instructions.compactMap { insn -> UInt64? in
            guard insn.controlFlow == .call,
                  let callee = DisassembledFunction.calleeName(of: insn),
                  DisassembledFunction.swiftAccessorProperty(callee)?.isGetter == false
                    || DisassembledFunction.isVoidValueWitness(callee)
            else { return nil }
            return insn.address
        })
        let resolvedARCCalls = function.instructions.contains {
            $0.facts.arcIdentityContract && !originalARCContracts.contains($0.address)
        }
        let resolvedNonThrowingABIContracts = Set(function.instructions.filter { $0.facts.nonThrowingABIContract }.map(\.address))
        let resolvedNamedABIContracts = Set(function.instructions.filter { DisassembledFunction.hasNamedABIContract($0) }.map(\.address))
        let resolvedSwiftErrorBodyProofs = Set(function.instructions.filter { $0.facts.bodyPreservesSwiftError }.map(\.address))
        let resolvedProjectionBodyProofs = Set(function.instructions.filter { $0.facts.bodyProjectsBoxedExistential }.map(\.address))
        var resolvedNamedABIChanges = resolvedNamedABIContracts.symmetricDifference(originalNamedABIContracts)
        if !resolvedNamedABIChanges.isEmpty, !tracer.stackProbeSlots.isEmpty {
            // The first trace already used these GOT slots' special stack-probe
            // transfer, which returns before reading declaration-dependent facts.
            // Keep the new binding for argument layout without repeating dataflow.
            for instruction in function.instructions where instruction.controlFlow == .call
                && instruction.branchTarget == nil && resolvedNamedABIChanges.contains(instruction.address) {
                if DisassembledFunction.calleeName(of: instruction) == "__chkstk_darwin",
                   case .loaded(let slot)? = analysis.indirectControlFlowTargets[instruction.address],
                   tracer.stackProbeSlots.contains(slot) {
                    resolvedNamedABIChanges.remove(instruction.address)
                }
            }
        }
        // A newly resolved SDK call can prove it does not receive the caller's
        // result buffer. Install that convention before repeating transfer;
        // otherwise the first opaque BLR permanently poisons its contents.
        var resolvedNamedDirectReturns = false
        for instruction in function.instructions where instruction.controlFlow == .call
            && tracer.calleeConventions[instruction.address] == nil {
            if Self.hasNamedDirectReturnContract(instruction, resolver: resolver) {
                tracer.calleeConventions[instruction.address] = .direct
                resolvedNamedDirectReturns = true
            }
        }
        // A generic result's buffer is as large as the type the call binds
        // it to, which the first trace's metadata argument names. Sized,
        // the words the callee wrote are that call's result (`copy(n) + 1`
        // read `return ?`).
        var wordSizedGenericResults = Set<UInt64>()
        for instruction in function.instructions where instruction.controlFlow == .call
            && tracer.calleeConventions[instruction.address] == .indirect(sizeBytes: nil) {
            guard let callee = DisassembledFunction.calleeName(of: instruction),
                  Self.bindsGenericResultToAWord(
                      callee: callee, arguments: analysis.callSites[instruction.address]?.arguments ?? [],
                      resolver: resolver, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex,
                      fieldMaps: typeFieldMaps)
            else { continue }
            tracer.calleeConventions[instruction.address] = .indirect(sizeBytes: 8)
            wordSizedGenericResults.insert(instruction.address)
        }
        if !resolvedVoidCalls.isEmpty || resolvedARCCalls || resolvedNamedDirectReturns || !wordSizedGenericResults.isEmpty
            || resolvedSwiftErrorBodyProofs != originalSwiftErrorBodyProofs
            || resolvedProjectionBodyProofs != originalProjectionBodyProofs
            || resolvedNonThrowingABIContracts != originalNonThrowingABIContracts
            || !resolvedNamedABIChanges.isEmpty {
            tracer.voidCallSites = resolvedVoidCalls
            analysis = tracer.reanalyze(function, entry: entry, cfg: cfg)
        }
        if tracer.provesObjCSuperInitializer != nil, let fieldMap {
            // An init-family spelling is a candidate. A declaration can
            // override that family, and a forwarded result needs no self
            // assignment. Look for the returned object re-used as the
            // receiver for this class's own ivar initialization.
            var considered = Set<UInt64>()
            for write in analysis.memoryWrites.values {
                guard case .callResult(let site) = write.base,
                      analysis.callSites[site]?.isObjCSuperInitCandidate == true,
                      !write.indexed, write.indexRegister == nil,
                      let offset = Int(exactly: write.displacement),
                      case .success = fieldMap.lookup(offset: offset, bytes: write.bytes),
                      considered.insert(site).inserted,
                      Self.forwardsObjCSuperResultAsSelf(at: site, in: function, cfg: cfg, analysis: analysis)
                else { continue }
                tracer.objcSuperResultAdoptions.insert(site)
            }
            if !tracer.objcSuperResultAdoptions.isEmpty {
                analysis = tracer.reanalyze(function, entry: entry, cfg: cfg)
            }
        }
        Probe.observe(analysis, of: function, cfg: cfg)
        if Probe.isActive {
            for insn in function.instructions where insn.branchTarget == nil
                && (insn.controlFlow == .call || insn.controlFlow == .branch)
                && function.switchTargets[insn.address] == nil
                && analysis.indirectControlFlowTargets[insn.address] == nil {
                Probe.record(insn.controlFlow == .call ? .unresolvedIndirectCall : .unresolvedIndirectBranch,
                             at: insn.address, ["text": .name(insn.text)])
            }
            for (address, targets) in function.switchTargets.sorted(by: { $0.key < $1.key }) {
                Probe.record(.jumpTable, at: address, ["cases": .int(targets.count)])
            }
        }
        let selfDispatchSites = Set(function.instructions.filter(\.isSelfDispatch).map(\.address))
        /// A call through self's own vtable slot is `self.member(…)`: the named
        /// implementation is only the one that runs when self is exactly its class.
        func displayCallee(_ callee: String, at site: UInt64) -> String {
            let display = demangleCache.presentation(of: callee)
            return selfDispatchSites.contains(site)
                ? DisassembledFunction.selfDispatchCall(display)
                : DisassembledFunction.strippedCallee(display)
        }
        // An async function returns by branching through its own context's
        // ResumeParent slot. Proven only when the tracer followed the pointer
        // from the seeded context to the `br`; such a branch is treated as the
        // `ret` it is, for the return value and for the structurer.
        let asyncReturns = Set(function.instructions.compactMap { insn -> UInt64? in
            guard insn.controlFlow == .branch, insn.branchTarget == nil,
                  analysis.indirectControlFlowTargets[insn.address] == .asyncResumeParent
            else { return nil }
            return insn.address
        })
        // A tail branch to an in-image body that writes neither x0 nor v0
        // and leaves only through `ret` hands back the registers it was
        // given: it is this function's return of what x0 and v0 hold at the
        // branch. It makes no call and stores only to its own stack, so the
        // return is all it does. `callGen` is `b sub_3e0`, and sub_3e0 is a lone `ret`
        // (`gen(a, t) { a }` specialized), so it returns its arg0; read as an
        // ordinary tail call it rendered `sub_3e0()` and no return at all.
        let ownAddresses = Set(function.instructions.map(\.address))
        let passthroughTailBranches = Set(function.instructions.compactMap { insn -> UInt64? in
            guard insn.controlFlow == .branch, let target = insn.branchTarget,
                  !ownAddresses.contains(target),
                  let summary = registerSummaries[target], !summary.mayWriteResult, !summary.mayWriteFloatResult,
                  summary.storesOnlyToStack,
                  // Entered, it must return: a body that keeps x0 but can
                  // trap or loop is still a call the reader has to see.
                  summary.leavesOnlyThroughReturn,
                  // x21 is Swift's error register: a body that may leave
                  // another value there changes a throwing caller's outcome
                  // after the branch, where its exit was read.
                  !summary.clobberedCalleeSaved.contains("x21")
            else { return nil }
            return insn.address
        })
        func isReturn(_ insn: Instruction) -> Bool {
            insn.controlFlow == .return || asyncReturns.contains(insn.address)
                || passthroughTailBranches.contains(insn.address)
        }
        // `swiftReturnRegister(of:)` declines every async function, because x0 at
        // its `ret` is stale. At a proven async return the result is in x0/v0,
        // but only for a type proven to travel in one register: an indirect
        // result arrives as a buffer pointer in x0, and the compiler then
        // branches through x0 itself (`ldr x0, [x22, #8]; br x0`).
        let asyncReturnRegister: SwiftReturnRegister? = {
            guard !asyncReturns.isEmpty, function.objcMethod == nil,
                  let type = Self.swiftReturnTypeName(of: function),
                  Self.isKnownDirectReturnType(type, classTypeIndex: classTypeIndex)
            else { return nil }
            return Self.swiftReturnRegister(forReturnType: type)
        }()
        var sites = analysis.callSites
        let adoptedObjCSuperResults = Set(sites.compactMap { address, site in
            site.adoptsObjCSuperResult ? address : nil
        })
        for insn in function.instructions where insn.controlFlow == .call || insn.controlFlow == .branch {
            guard let callee = DisassembledFunction.calleeName(of: insn),
                  Self.callResultBank(of: callee, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, fieldMaps: typeFieldMaps, cache: callResultBanks) == .notOneRegister
            else { continue }
            switch sites[insn.address]?.indirectResult {
            case .frame?, .indirectResultField?: continue
            default: multiWordResultSites.insert(insn.address)
            }
        }
        // A resolved unconditional branch outside this function is a tail call.
        // Keep internal CFG branches out: they have no callee name.
        for insn in function.instructions where insn.controlFlow == .branch {
            if DisassembledFunction.calleeName(of: insn) != nil,
               let site = analysis.branchSites[insn.address] {
                sites[insn.address] = site
            }
        }
        // A proven scalar signature, or a runtime entry point's known C arity,
        // fixes arity even when no register value survives tracking.
        // Positional snapshots intentionally omit trailing unknowns, and a
        // snapshot with nothing in it is not recorded, so absence of a
        // snapshot is not evidence of zero parameters: `memmove` whose
        // operands were all loaded through an unknown pointer read
        // `memmove()`.
        //
        // A direct call or tail call to an undeclared C import, by name: its
        // arity is unknown, not absent. Not a call through a register the
        // tracer resolved, which may land on an in-image body (`blr x8`
        // into `twice(long)`), nor an in-image callee with a summary.
        let namedABISites = Set(function.instructions.filter { DisassembledFunction.hasNamedABIContract($0) }.map(\.address))
        let projectionBodySites = Set(function.instructions.filter { $0.facts.bodyProjectsBoxedExistential }.map(\.address))
        let unprovenARCSites = Set(function.instructions.lazy.filter { insn in
            guard insn.controlFlow == .call || insn.controlFlow == .branch
                    || insn.controlFlow == .conditionalBranch else { return false }
            return DisassembledFunction.calleeName(of: insn).map(DisassembledFunction.isARCReferenceHelper) == true
                && !insn.facts.arcIdentityContract
        }.map(\.address))
        let undeclaredCImportCalls = Set(function.instructions.lazy.filter { insn in
            let mnemonic = insn.text.prefix { $0 != " " && $0 != "\t" }
            guard mnemonic == "bl" || mnemonic == "b" || insn.controlFlow == .call
                    || insn.controlFlow == .branch || insn.controlFlow == .conditionalBranch else { return false }
            let unboundDeclaration = !namedABISites.contains(insn.address) && callTargets[insn.address] == nil
                && DisassembledFunction.calleeName(of: insn).map { callee in
                    (DisassembledFunction.knownCArity(of: callee) != nil
                        || DisassembledFunction.cPrototype(of: callee) != nil
                        || Self.cFormatVariadics[callee] != nil)
                        && DisassembledFunction.knownLanguageArity(of: callee) == nil
                } == true
            let unprovenProjection = !projectionBodySites.contains(insn.address) && callTargets[insn.address] == nil
                && DisassembledFunction.calleeName(of: insn).map(DisassembledFunction.isBoxedExistentialProjectionName) == true
            return (mnemonic == "bl" || mnemonic == "b")
                && DisassembledFunction.calleeName(of: insn).map(Self.isUndeclaredCSymbol) == true
                || unprovenProjection
                || (unboundDeclaration && (insn.controlFlow == .call || insn.controlFlow == .branch
                                          || insn.controlFlow == .conditionalBranch))
                || (unprovenARCSites.contains(insn.address) && callTargets[insn.address] == nil)
        }.map(\.address))
        var unprovenGenericLayoutSites = Set<UInt64>()
        var unplacedSetterValueSites = Set<UInt64>()
        for insn in function.instructions
        where insn.controlFlow == .call || insn.controlFlow == .branch {
            guard let callee = DisassembledFunction.calleeName(of: insn) else { continue }
            if Self.isSwiftCall(insn, swiftTargets: swiftTargets),
               Self.ordinarySetterAssignedValueType(callee) != nil {
                let name = layoutName(at: insn.address, callee: callee)
                // A declined receiver/value ABI does not erase the setter's
                // assigned source value. Compute this for existing snapshots
                // as well as missing ones, without requiring a body summary.
                if Self.swiftCallArgumentLayout(callee: name, enumCaseIndex: enumCaseIndex,
                       classTypeIndex: classTypeIndex, fieldMaps: typeFieldMaps) == nil,
                   Self.swiftCallArgumentLayout(callee: name, enumCaseIndex: enumCaseIndex,
                       classTypeIndex: classTypeIndex, anyContext: true, fieldMaps: typeFieldMaps) == nil {
                    unplacedSetterValueSites.insert(insn.address)
                }
            }
            if callee.hasPrefix("generic specialization <") {
                let name = layoutName(at: insn.address, callee: callee)
                // A printed source formal and a declined concrete layout do
                // not establish zero arguments. Neither body absence nor a
                // trailing run of unknown machine values proves its arity.
                // Zero-formal calls (including proved dropped formals) stay
                // zero-formal; metadata, x20 and x8 are not source arguments.
                if let signature = DisassembledFunction.splitSignature(name),
                   let range = DisassembledFunction.outermostArgumentListRange(of: signature.head),
                   !signature.head[range].trimmingCharacters(in: .whitespaces).isEmpty,
                   Self.swiftCallArgumentLayout(callee: name, enumCaseIndex: enumCaseIndex,
                       classTypeIndex: classTypeIndex, fieldMaps: typeFieldMaps) == nil,
                   Self.swiftCallArgumentLayout(callee: name, enumCaseIndex: enumCaseIndex,
                       classTypeIndex: classTypeIndex, anyContext: true, fieldMaps: typeFieldMaps) == nil {
                    unprovenGenericLayoutSites.insert(insn.address)
                }
            }
            guard sites[insn.address] == nil else { continue }
            // So does an in-image callee whose body proves an integer or
            // floating-point input, including an exact direct branch alias:
            // an unknown argument is still present. For example, `readsFirst(?)`
            // when its argument was loaded through an unknown pointer.
            guard unprovenTypedErrorSites.contains(insn.address)
                    || unprovenGenericLayoutSites.contains(insn.address)
                    || unplacedSetterValueSites.contains(insn.address)
                    || DisassembledFunction.knownCArity(of: callee) != nil
                    || Self.isStringInstanceGetter(callee)
                    || (Self.swiftCallArgumentLayout(
                        callee: layoutName(at: insn.address, callee: callee),
                        enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, fieldMaps: typeFieldMaps
                    ) ?? Self.swiftCallArgumentLayout(
                        callee: layoutName(at: insn.address, callee: callee),
                        enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, anyContext: true, fieldMaps: typeFieldMaps
                    )).map({ !$0.slots.isEmpty || $0.unplaced > 0 }) == true
                    || (!(callTargets[insn.address] != nil && DisassembledFunction.knownArityNameMayHaveTwin(callee))
                        && Self.cPrototypeLayout(callee: callee) != nil)
                    || insn.branchTarget.flatMap({ registerSummaries[$0] }).map({
                        $0.provenArgumentCount > 0 || $0.provenFloatArgumentCount > 0
                    }) == true
                    // An undeclared C callee's arity is unknown, which is
                    // not zero: `P()` read as a call with no arguments.
                    || undeclaredCImportCalls.contains(insn.address)
            else { continue }
            sites[insn.address] = CallSite()
        }
        // An absent value snapshot must not erase a positive input contract.
        // Resolve numeric targets independently of callee naming; a register
        // branch may acquire its name only after the original snapshot loop.
        func resolvedTransferTarget(_ insn: Instruction) -> UInt64? {
            insn.branchTarget ?? {
                switch analysis.indirectControlFlowTargets[insn.address] {
                case .address(let address)?, .immediate(let address)?: address
                default: nil
                }
            }()
        }
        // Entry metadata is a contract even without a usable body summary.
        // callTargets deliberately contains only summarized bodies, so it
        // cannot decide this ABI-specific source layout.
        let goNoSourceArgumentSites: Set<UInt64> = if let goFunctions {
            Set(function.instructions.compactMap { insn in
                guard insn.controlFlow == .call || insn.controlFlow == .branch,
                      !asyncReturns.contains(insn.address), function.switchTargets[insn.address] == nil,
                      let target = resolvedTransferTarget(insn),
                      goFunctions.hasNoSourceArguments(at: target) else { return nil }
                if insn.controlFlow == .branch && ownAddresses.contains(target) { return nil }
                return insn.address
            })
        } else { [] }
        var unavailableBodyInputSites = Set<UInt64>()
        for insn in function.instructions where sites[insn.address] == nil {
            guard insn.controlFlow == .call || insn.controlFlow == .branch,
                  !asyncReturns.contains(insn.address),
                  function.switchTargets[insn.address] == nil else { continue }
            let target = resolvedTransferTarget(insn)
            if insn.controlFlow == .branch,
               function.objcMethod.map({ !$0.returnsVoid }) == true,
               insn.facts.arcIdentityContract {
                sites[insn.address] = CallSite()
                continue
            }
            guard let target, insn.controlFlow == .call || !ownAddresses.contains(target) else { continue }
            if let summary = registerSummaries[target] {
                // Keep the body-input policy even without tracked values.
                // MUST reads establish a concrete prefix. A call or tail
                // can forward an unknown extent; retain that uncertainty
                // without promoting resolved BL-only MAY reads to parameters.
                guard summary.provenArgumentCount > 0 || summary.provenFloatArgumentCount > 0
                        || summary.readsIncomingStack || summary.mayReadFloatArguments != 0
                        || (summary.hasOpaqueInputTransfer && summary.argumentCount > 0) else { continue }
            } else {
                // A missing body does not erase a Swift getter's zero-formal
                // contract. Its hidden receiver follows the existing layouts;
                // it is not an unbounded list of source arguments.
                let callee = DisassembledFunction.calleeName(of: insn) ?? resolver.callTargetName(at: target)
                let zeroFormalGetter = (swiftTargets.contains(target) || Self.isSwiftCall(insn, swiftTargets: swiftTargets))
                    && callee.map { DisassembledFunction.swiftAccessorProperty($0)?.isGetter == true
                        && !$0.contains(".subscript") } == true
                if !zeroFormalGetter { unavailableBodyInputSites.insert(insn.address) }
            }
            sites[insn.address] = CallSite()
        }
        // A property getter is often `ldr x0, [x20, #n]; ret` — no calls at all.
        // Bailing on `sites.isEmpty` alone would skip field naming for precisely
        // the functions it is most useful in.
        // So is a function whose only transfer out is a `br` through a
        // register: it needs its `jump=` note, or it reads as a leaf.
        guard !sites.isEmpty || !analysis.selfFieldAccesses.isEmpty
                || !analysis.exitValues.isEmpty || !analysis.exitFloatValues.isEmpty
                || !analysis.exitIndirectResults.isEmpty
                || !analysis.loopInitializations.isEmpty
                || DisassembledFunction.splitSignature(function.analysisDisplayName)?.isThrowing == true
                || function.instructions.contains(where: { $0.controlFlow == .branch && $0.branchTarget == nil })
        else {
            // No facts is still an observed unknown result, not an absent exit.
            // Do not run unrelated enrichment when only this contract is known:
            // the exit, and the stores no other fact describes, are all added.
            let stores = Self.leafMemoryWrites(function, analysis: analysis)
            guard function.hasProvenMachineValueReturn || !stores.isEmpty else {
                return function.retainingCFG(cfg)
            }
            let type = DisassembledFunction.splitSignature(function.analysisDisplayName)?.result
                ?? function.objcMethod?.signature ?? "unknown"
            let instructions = function.instructions.map { insn in
                if let statement = stores[insn.address] {
                    var facts = insn.facts
                    facts.statement = .assignment(statement)
                    return Instruction(
                        address: insn.address, text: insn.text,
                        annotation: [insn.annotation, statement].compactMap { $0 }.joined(separator: "  "),
                        controlFlow: insn.controlFlow, branchTarget: insn.branchTarget,
                        callArguments: insn.callArguments, callSelf: insn.callSelf,
                        resultConsumed: insn.resultConsumed, sourceType: insn.sourceType, detail: insn.detail,
                        calleeDisplayName: insn.calleeDisplayName, callee: .kept(insn.callee), facts: facts)
                }
                guard insn.controlFlow == .return, function.hasProvenMachineValueReturn else { return insn }
                Probe.record(.returnOutcome, at: insn.address, ["status": .label("unknown"), "type": .name(type)])
                var facts = insn.facts
                facts.exit = .normal("?")
                return Instruction(
                    address: insn.address, text: insn.text,
                    annotation: [insn.annotation, facts.exit?.note].compactMap { $0 }.joined(separator: "  "),
                    controlFlow: insn.controlFlow, branchTarget: insn.branchTarget,
                    callArguments: insn.callArguments, callSelf: insn.callSelf,
                    resultConsumed: insn.resultConsumed, sourceType: insn.sourceType, detail: insn.detail,
                    calleeDisplayName: insn.calleeDisplayName, callee: .kept(insn.callee), facts: facts)
            }
            return function.replacingInstructions(instructions).retainingCFG(cfg)
        }

        // The no-payload enum self is, when x20 holds its address.
        let selfEnumType: String? = if case .swiftInstance? = entry {
            Self.swiftEnumSelfType(of: function, enumCaseIndex: enumCaseIndex)
        } else { nil }

        // Facts of the function's own signature, read once rather than at
        // every instruction: each parses the demangled name, and the return
        // register walks the CFG.
        // A function no signature describes returns what its callers prove
        // it does (`callerProvenResult`): one of them reads x0 after calling
        // it, and none reads x1, v0, v1 or the error register.
        let provenMachineValueReturn = function.hasProvenMachineValueReturn || callerProvenResult != nil
        let signatureReturnsValue = DisassembledFunction.signatureReturnsValue(
            displayName: function.analysisDisplayName, objcSignature: function.objcMethod?.signature)
            || callerProvenResult != nil
        let functionReturnRegister = Self.swiftReturnRegister(
            of: function, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, cfg: cfg)
            ?? callerProvenResult

        // Callee name per call/tail-call address, for nesting result expressions.
        var calleeByAddress: [UInt64: String] = [:]
        for insn in function.instructions
        where insn.controlFlow == .call || insn.controlFlow == .branch {
            calleeByAddress[insn.address] = DisassembledFunction.calleeName(of: insn)
        }
        // A direct method (`__attribute__((objc_direct))`) is called by its
        // symbol and takes no `_cmd`: its first keyword is in x1. Rendered as
        // a send that skips x1, `mix:with:` read `[arg0 mix:arg2 with:?]`,
        // each argument one register late (`Self.isDirectObjCMethod`).
        var directObjCSites: Set<UInt64> = []
        if let objcIndex {
            for (address, callee) in calleeByAddress {
                if let target = callTargets[address],
                   Self.isDirectObjCMethod(callee, at: target, in: objcIndex) {
                    directObjCSites.insert(address)
                }
            }
        }

        // Missing body summaries and demangled names are not external ABI
        // proof. Both receiver consumers use the same exact loader binding.
        var importedStringReceiverSites: Set<UInt64> = []
        /// The calls bound to a function of a library the system does not
        /// ship, whose build this image holds no record of.
        // The imported structs whose defining library shows them passed by
        // address: an instance member of one takes `self` in x20.
        let importedByAddressTypes = ProviderEvidence.byAddressTypes(for: resolver.machO)
        var programLibrarySites: Set<UInt64> = []
        for insn in function.instructions where calleeByAddress[insn.address] != nil {
            let imported: ImportedFunctionReference?
            if let target = insn.branchTarget {
                imported = resolver.importedFunction(at: target)
            } else {
                imported = analysis.indirectControlFlowTargets[insn.address].flatMap { resolver.importedFunction(for: $0) }
            }
            if let imported, imported.isStringHasPrefix,
               resolver.demangleSymbol(imported.rawSymbol) == calleeByAddress[insn.address] {
                importedStringReceiverSites.insert(insn.address)
            }
            if let imported, !imported.isSystemLibrary,
               resolver.demangleSymbol(imported.rawSymbol) == calleeByAddress[insn.address] {
                programLibrarySites.insert(insn.address)
            }
        }

        // x20 is `self` only under the Swift calling convention; for any
        // other callee it's a callee-saved register the caller happens to be
        // using, and calling it `self` would be a fabrication. Decided once
        // per call, so the call's statement, its binding and its spelling
        // inside another expression all name the same `self`.
        // The register each seeded parameter arrived in.
        let entryArgumentRegisters: [String: Int] = switch entry {
        case .swiftFunction(let map, _, _, _, _)?, .swiftInstance(let map, _, _)?: map
        default: [:]
        }
        /// `values`, the registers from x`first` on, without its trailing run
        /// of unknowns and of registers still holding their own entry value:
        /// those were left by the caller, not set up for the call. Earlier
        /// ones stay, since a pass-through receiver or argument is real
        /// (`[arg0 take:3 and:4]`).
        func withoutTrailingEntryValues(_ values: [AbstractValue], from first: Int) -> [AbstractValue] {
            var values = values
            while let last = values.last,
                  last == .unknown || entryArgumentRegisters["x\(first + values.count - 1)"]
                    .map({ last == .argument($0) }) == true {
                values.removeLast()
            }
            return values
        }
        // The parameters this function received as `inout`, whose entry
        // register holds an address.
        let inoutArguments: Set<Int> = {
            guard let signature = DisassembledFunction.splitSignature(function.analysisDisplayName),
                  let range = DisassembledFunction.outermostArgumentListRange(of: signature.head)
            else { return [] }
            let parameters = DisassembledFunction.splitTopLevelArguments(signature.head[range])
            return Set(parameters.indices.filter { Self.parameterType(parameters[$0]).hasPrefix("inout ") })
        }()
        /// Whether `value` is provably an address: a frame slot, a static
        /// address, this function's own `self` or a field of it, an indirect
        /// result, or an `inout` parameter.
        func isAddressValue(_ value: AbstractValue) -> Bool {
            switch value {
            case .frame, .address, .selfPointer, .selfField, .indirectResultPointer, .indirectResultField: true
            case .argument(let index): inoutArguments.contains(index)
            default: false
            }
        }
        let instructionIndexByAddress = Dictionary(
            function.instructions.enumerated().map { ($0.element.address, $0.offset) }, uniquingKeysWith: { first, _ in first })
        // Each move of a register into sp, numbered in address order: the
        // number names the stack buffer that move allocates. An address
        // would name the same buffer differently in a slid image.
        let stackBufferNumbers: [UInt64: Int] = {
            let moves = function.instructions.filter { insn in
                guard let operands = insn.detail?.operands, operands.count == 2,
                      insn.text.hasPrefix("mov"), operands[0].operand.register?.kind == .stackPointer,
                      let source = operands[1].operand.register
                else { return false }
                return source.kind == .gpr && source.key != "x29"
            }
            return Dictionary(moves.enumerated().map { ($0.element.address, $0.offset) }, uniquingKeysWith: { first, _ in first })
        }()
        let branchTargetAddresses = Set(function.instructions.compactMap { insn in
            insn.controlFlow == .call ? nil : insn.branchTarget
        })
        /// The general registers `callee`'s formals take, when every one of
        /// them is proven: a by-value `self` starts in the register after.
        func formalGeneralRegisterCount(of callee: String) -> Int? {
            guard let signature = DisassembledFunction.splitSignature(callee),
                  let range = DisassembledFunction.outermostArgumentListRange(of: signature.head)
            else { return callee.contains(".getter : ") ? 0 : nil }
            var count = 0
            for parameter in DisassembledFunction.splitTopLevelArguments(signature.head[range]) {
                let type = Self.parameterType(parameter)
                guard !type.hasPrefix("inout ") else { count += 1; continue }
                switch SwiftLowering.of(type, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
                case .oneInteger: count += 1
                case .oneFloat, .zeroSized: break
                case .direct, .unknown: return nil
                }
            }
            return count
        }
        /// How many general registers the call at `insn` may hand back.
        func resultGeneralRegisterBound(of insn: Instruction) -> Int {
            guard Self.isSwiftCall(insn, swiftTargets: swiftTargets) else { return 2 }
            guard let callee = calleeByAddress[insn.address] else { return 4 }
            if callee.hasSuffix(" -> ()") { return 0 }
            guard let result = Self.swiftReturnTypeName(forDemangledName: callee) else { return 4 }
            switch SwiftLowering.of(result, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
            case .zeroSized, .oneFloat: return 0
            case .oneInteger: return 1
            case .direct, .unknown: return 4
            }
        }
        /// Whether a by-value `self` is ruled out at the call at `address`.
        /// It would start in the general register after the formals, which
        /// the caller has to set. When, walking back in a straight line, an
        /// earlier call is reached before anything wrote that register, and
        /// that call cannot have returned in it, the register holds what the
        /// earlier callee left: no `self`. Then `self` is indirect and x20
        /// is the only place for it.
        func byValueSelfIsRuledOut(callee: String, at address: UInt64) -> Bool {
            guard let first = formalGeneralRegisterCount(of: callee), first < 8,
                  var index = instructionIndexByAddress[address] else { return false }
            let key = "x\(first)", narrow = "w\(first)"
            while index > 0 {
                // A join: some other path may have set the register.
                guard !branchTargetAddresses.contains(function.instructions[index].address) else { return false }
                index -= 1
                let insn = function.instructions[index]
                if insn.controlFlow == .call {
                    return insn.branchTarget != nil && first >= resultGeneralRegisterBound(of: insn)
                }
                guard insn.controlFlow == .sequential, let written = insn.detail?.writtenRegisterKeys,
                      !written.contains(key), !written.contains(narrow) else { return false }
            }
            return false
        }
        /// Whether x8 at the call at `address` is an address of this
        /// function's making, written for the call: a frame or static
        /// address whose write nothing reads before the call. x8 does not
        /// survive a call, so such a write is the callee's or dead. An x8
        /// this function only received, or one it wrote and used itself, is
        /// no evidence of what the callee takes.
        func resultAddressIsSetForCall(_ value: AbstractValue, at address: UInt64) -> Bool {
            switch value {
            case .frame, .address: break
            default: return false
            }
            guard var index = instructionIndexByAddress[address] else { return false }
            while index > 0 {
                guard !branchTargetAddresses.contains(function.instructions[index].address) else { return false }
                index -= 1
                let insn = function.instructions[index]
                guard insn.controlFlow == .sequential, let detail = insn.detail,
                      !detail.readRegisterKeys.contains("x8"), !detail.readRegisterKeys.contains("w8")
                else { return false }
                if detail.writtenRegisterKeys.contains("x8") { return true }
            }
            return false
        }
        /// The types a call of this function returns through a result
        /// address it was handed. A type returned indirectly has more than
        /// four words or no fixed layout here, and the same rule passes it
        /// indirectly as a `self`: by address, in x20.
        let indirectlyReturnedTypes: Set<String> = {
            var types = Set<String>()
            for insn in function.instructions {
                guard let site = sites[insn.address], resultAddressIsSetForCall(site.indirectResult, at: insn.address),
                      Self.isSwiftCall(insn, swiftTargets: swiftTargets),
                      let callee = calleeByAddress[insn.address],
                      let result = Self.swiftReturnTypeName(forDemangledName: callee) else { continue }
                types.insert(result)
            }
            return types
        }()
        /// The instance members of a program library's value types that are
        /// the only thing that can take some value this function writes to
        /// x20. x20 is callee-saved, so a value written there that no
        /// instruction of this function reads before it is replaced is
        /// either dead or a callee's context register input. The compiler
        /// emits no dead write, so when every call in its reach that could
        /// take x20 is to one member, that member takes it. The proof is the
        /// member's, not its type's: a mutating member takes `self` by
        /// address where a non-mutating one of the same one-word type takes
        /// it by value, and their names do not say which is which.
        let soleContextConsumerCallees: Set<String> = {
            guard !programLibrarySites.isEmpty else { return [] }
            let instructions = function.instructions
            var proven = Set<String>()
            for (start, write) in instructions.enumerated()
            where write.controlFlow == .sequential && write.detail?.writtenRegisterKeys.contains("x20") == true {
                var consumer: String?
                var sound = true
                var seen = Set<Int>()
                var work = [start + 1]
                walk: while let index = work.popLast() {
                    guard index < instructions.count else { sound = false; break }
                    guard seen.insert(index).inserted else { continue }
                    let insn = instructions[index]
                    guard let detail = insn.detail else { sound = false; break }
                    let leavesFunction = insn.controlFlow == .branch
                        && insn.branchTarget.map { instructionIndexByAddress[$0] == nil } != false
                        && function.switchTargets[insn.address] == nil
                    if insn.controlFlow == .call || leavesFunction {
                        // What this callee may do with x20.
                        guard let target = insn.branchTarget else { sound = false; break walk }
                        if let summary = registerSummaries[target] {
                            guard summary.provenEntryRegisterReads & (1 << 20) == 0,
                                  summary.mayReadRegisters & (1 << 20) == 0 else { sound = false; break walk }
                        } else if resolver.importedFunction(at: target) == nil {
                            // A body of this image with no summary: unread.
                            sound = false; break walk
                        } else if Self.isSwiftCall(insn, swiftTargets: swiftTargets) {
                            guard let callee = calleeByAddress[insn.address] else { sound = false; break walk }
                            if !DisassembledFunction.takesNoSelf(callee),
                               !DisassembledFunction.receivesThinMetatype(callee, classTypeIndex: classTypeIndex) {
                                guard programLibrarySites.contains(insn.address),
                                      let owner = Self.qualifiedSelfTypeFromDemangledName(callee),
                                      classTypeIndex.isValueType(owner),
                                      consumer == nil || consumer == callee else { sound = false; break walk }
                                consumer = callee
                            }
                        }
                        if insn.controlFlow == .call { work.append(index + 1) }
                        continue
                    }
                    // This function's own use of the value ends the proof.
                    guard !detail.readRegisterKeys.contains("x20"), !detail.readRegisterKeys.contains("w20")
                    else { sound = false; break }
                    // Replaced: this path's reach ends here.
                    if detail.writtenRegisterKeys.contains("x20") { continue }
                    switch insn.controlFlow {
                    case .sequential: work.append(index + 1)
                    case .conditionalBranch:
                        guard let target = insn.branchTarget, let next = instructionIndexByAddress[target]
                        else { sound = false; break walk }
                        work.append(next); work.append(index + 1)
                    case .branch:
                        if let targets = function.switchTargets[insn.address] {
                            for target in targets {
                                guard let next = instructionIndexByAddress[target] else { sound = false; break walk }
                                work.append(next)
                            }
                        } else if let target = insn.branchTarget, let next = instructionIndexByAddress[target] {
                            work.append(next)
                        } else { sound = false; break walk }
                    // Still live at a return: an output this does not model.
                    default: sound = false; break walk
                    }
                }
                if sound, let consumer { proven.insert(consumer) }
            }
            return proven
        }()
        var selfValueBySite: [UInt64: AbstractValue] = [:]
        /// The `self` words a value method or getter takes after (or as) its
        /// formals, by site: the ones every path that renders the call shows.
        var valueSelfBySite: [UInt64: AbstractValue] = [:]
        for insn in function.instructions {
            // A protocol witness is always entered with `self` in x20
            // (WitnessMethod is a swiftself convention): the value's address,
            // or the metatype of a static requirement. A witness named by
            // its shape is no named Swift call, so it is taken here.
            if let site = sites[insn.address], let callee = calleeByAddress[insn.address],
               Self.genericShapeWitness(callee) != nil {
                if site.x20Value != .unknown { selfValueBySite[insn.address] = site.x20Value }
                continue
            }
            // A witness named from its requirement is entered the same
            // way, and its signature lays out only the formals: `x.area()`
            // read `G.Shape.area() witness for A()`, a call with no
            // receiver. Where x20 was not followed the receiver is still
            // there, and reads `self: ?`.
            if let site = sites[insn.address], insn.facts.witnessRequirement != nil {
                selfValueBySite[insn.address] = site.x20Value
                continue
            }
            guard var site = sites[insn.address], Self.isSwiftCall(insn, swiftTargets: swiftTargets),
                  !importedStringReceiverSites.contains(insn.address)
            else { continue }
            // x20 not written since the last call is still the receiver of a
            // callee whose own name proves it a class instance member: x20
            // is callee-saved, so `c.m1() + c.m2()` passes c to both, and
            // the second read `P7.K.m2()`.
            // A dispatch through self's vtable already renders as `self.m(…)`.
            if site.selfValue == .unknown, !insn.isSelfDispatch, let callee = calleeByAddress[insn.address],
               Self.isClassInstanceMember(callee, classTypeIndex: classTypeIndex) {
                site.selfValue = site.x20Value
            }
            // A dispatch thunk is entered with `self` in x20: a class
            // method's object or metatype, a protocol requirement's value
            // address or Self metatype. Its caller cannot leave that out,
            // because the implementation is another module's. x20 is
            // callee-saved, so a receiver set before an earlier call is
            // still the receiver: `makeShape(n).area()` keeps the result
            // buffer in x20 across `swift_getOpaqueTypeConformance2`, and
            // read `area()`.
            let isThunk = calleeByAddress[insn.address]?.hasPrefix(Self.dispatchThunkPrefix) == true
            if site.selfValue == .unknown, isThunk {
                // Size-optimized code sets x20 in an outlined helper, and
                // nothing here follows it: the call still has a receiver.
                guard site.x20Value != .unknown else {
                    selfValueBySite[insn.address] = .unknown
                    continue
                }
                site.selfValue = site.x20Value
            }
            // A member of a type this function proves is passed by address
            // has a receiver in x20 whether or not its value was followed.
            // Printed with none, `Five.sum(3)` reads as a call that takes
            // none; the receiver is there and unknown.
            if site.selfValue == .unknown, programLibrarySites.contains(insn.address),
               let callee = calleeByAddress[insn.address],
               // A static's name yields no owner here, so it gets none.
               let owner = Self.qualifiedSelfTypeFromDemangledName(callee), classTypeIndex.isValueType(owner),
               indirectlyReturnedTypes.contains(owner) || soleContextConsumerCallees.contains(callee)
                || importedByAddressTypes.contains(owner) {
                selfValueBySite[insn.address] = .unknown
                continue
            }
            guard site.selfValue != .unknown else { continue }
            // A String result's second word moved into x20 is no receiver.
            if case .callResultHigh = site.selfValue { continue }
            // An in-image receiver requires positive entry-x20 use. A MAY
            // read of an overlapping save through an escaped frame proves
            // no context-self ABI and must not replace an ordinary argument.
            if let target = insn.branchTarget, let summary = registerSummaries[target],
               summary.provenEntryRegisterReads & (1 << 20) == 0 {
                continue
            }
            if let callee = calleeByAddress[insn.address] {
                if DisassembledFunction.receivesThinMetatype(callee, classTypeIndex: classTypeIndex)
                    || DisassembledFunction.takesNoSelf(callee)
                    || Self.signatureSpecializationRewritesSelf(callee) { continue }
                // An instance member of a struct or enum takes `self` in x20
                // only by address: when it is mutating, or the type is
                // resilient or address-only. Otherwise `self` is its words
                // after the formals and x20 is the caller's own. For a type
                // of a library the program brings, the import says none of
                // that and there is no body to read, so what the caller wrote
                // to x20 is not proven the receiver, an address included,
                // unless the register a by-value `self` would start in is
                // provably what an earlier call left there
                // (`byValueSelfIsRuledOut`). The call still has a receiver,
                // which is unknown.
                if programLibrarySites.contains(insn.address),
                   let owner = Self.qualifiedSelfTypeFromDemangledName(callee),
                   classTypeIndex.isValueType(owner),
                   !indirectlyReturnedTypes.contains(owner),
                   !importedByAddressTypes.contains(owner),
                   !soleContextConsumerCallees.contains(callee),
                   !byValueSelfIsRuledOut(callee: callee, at: insn.address) {
                    selfValueBySite[insn.address] = .unknown
                    continue
                }
                // A frozen standard-library struct's method takes `self` in
                // x20 only by address, when it is mutating; a non-mutating
                // one takes `self`'s words after its formals, and a static
                // one a thin metatype, nothing. Its name does not say which,
                // so x20 is `self` only when it holds an address:
                // `String.UTF16View.index(self: ((arg0 >>ᵁ 14) & 3), 15, …)`
                // named a scalar left in x20 as the view.
                if let isStatic = Self.standardLibraryStructMethod(callee),
                   isStatic || !isAddressValue(site.selfValue) { continue }
                // The same for any system struct or enum:
                // `_ArrayBuffer._isNative.getter(self: arg0, …)` named the
                // caller's x20, where the buffer is the one word in x0.
                // A specialization keeps the convention: `generic
                // specialization <Diagnostic> of _ArrayBuffer._consumeAndCreateNew`
                // takes the buffer in x3, after its formals, and only saves x20.
                if let isStatic = Self.systemValueTypeMember(callee),
                   isStatic || !isAddressValue(site.selfValue) { continue }
                // Nor does a global variable's addressor.
                if DisassembledFunction.isGlobalVariableAddressor(callee) { continue }
                // A value a call declared to return as a plain scalar is no
                // receiver: no method takes an Int as its self, by value or
                // by address. A caller that parks such a result in x20
                // (callee-saved) across the next call made `Pair.sum(self:
                // r0, 1)` and `Mode.code(self: r0)` of m1's Int.
                if case .callResult(let producer) = site.selfValue,
                   let producerName = calleeByAddress[producer],
                   let result = DisassembledFunction.splitSignature(producerName)?.result,
                   Self.plainScalarTypes.contains(result) { continue }
                // A free function, `Module.name(…)`, has no `self`; nor does a
                // specialization of one, whose name prints the original's
                // after its clause (`function signature specialization
                // <Arg[0] = Dead> of DeadArgs.helperI(…)` read `self=r0` for a
                // value its caller kept in x20).
                if let signature = DisassembledFunction.splitSignature(Self.withoutSpecializationClauses(callee)),
                   let range = DisassembledFunction.outermostArgumentListRange(of: signature.head) {
                    // A generic free function prints its own parameters
                    // last, `Module.name<A where A: P>(…)`: without them it
                    // is `Module.name`. A method of a generic type keeps its
                    // type's clause in the middle and is no free function.
                    let name = Self.withoutTrailingGenericClause(signature.head[..<range.lowerBound].dropLast())
                    if name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }),
                       name.filter({ $0 == "." }).count == 1 { continue }
                }
            }
            selfValueBySite[insn.address] = site.selfValue
        }

        /// A selector proven by either a modern per-selector message stub or an
        /// old-style selref in x1. Stack values are never appended to a call
        /// merely because they happen to exist: only a known variadic selector
        /// makes those fresh stack stores part of the source argument list.
        func selectorName(callee: String, arguments: [AbstractValue]) -> String? {
            if callee.hasPrefix("objc_msgSend"), let marker = callee.firstIndex(of: "$") {
                return String(callee[callee.index(after: marker)...])
            }
            guard callee == "objc_msgSend" || callee.hasPrefix("objc_msgSendSuper"),
                  arguments.count > 1,
                  case .loaded(let slot) = arguments[1]
            else { return nil }
            return resolver.selector(at: slot)
        }

        if let objcIndex {
            for (address, site) in sites {
                guard let callee = calleeByAddress[address],
                      let selector = selectorName(callee: callee, arguments: site.arguments),
                      objcIndex.selectorMayReturnAggregate(selector)
                else { continue }
                // Both words of this result are named where they are read.
                if let send = provenSend(callee, site), objcIndex.outgoingReturnsTwoIntegerWords(
                    selector: send.selector, className: send.className, isClassMethod: send.isClass) {
                    twoWordObjCResultSites.insert(address)
                    continue
                }
                if let send = provenSend(callee, site), objcIndex.outgoingReturnsTwoDoubles(
                    selector: send.selector, className: send.className, isClassMethod: send.isClass) {
                    twoWordObjCResultSites.insert(address)
                    twoDoubleObjCResultSites.insert(address)
                    continue
                }
                // Keep the existing FP proof for a send to self: SDK `scale`
                // is globally ambiguous, but self's own declarations may all
                // prove one float. Do not override any indexed aggregate veto
                // or infer a superclass's declaration from the current owner.
                if SDKSelectorReturns.table[selector] == "h",
                   callee == "objc_msgSend" || callee.hasPrefix("objc_msgSend$"),
                   site.arguments.first == .selfPointer, let method = function.objcMethod,
                   objcIndex.selectorReturnsOneFloat(selector, className: method.className,
                                                    isClassMethod: method.isClassMethod) == true,
                   !objcIndex.selectorHasAggregateDeclaration(selector) {
                    continue
                }
                nonScalarObjCResultSites.insert(address)
            }
        }

        func isVariadicObjCSelector(_ selector: String) -> Bool {
            DisassembledFunction.MessageSend.isVariadicSelector(selector)
        }

        /// Whether the code just before the call at `address` leaves a value
        /// in v0–v7 for it: inside the call's block and after the previous
        /// call, one of them is written (`fmov d0, #1.5`, `ldr d0, [x1]`) and
        /// not then stored to memory. A register written and stored was a
        /// temporary for a copy (`ldr d0, [x8]; str d0, [sp]` building a block
        /// literal, `movi v0.2d, #0; stp q0, q0, [sp]` zeroing a struct, a
        /// variadic double put on the stack).
        let instructionIndex = Dictionary(
            function.instructions.enumerated().map { ($1.address, $0) }, uniquingKeysWith: { first, _ in first })
        let blockStarts = Set(function.instructions.compactMap(\.branchTarget))
        /// How many of v0–v7 hold one of the function's own arguments at its
        /// entry. Such an argument, untouched from the entry to a send, is a
        /// value left for it too: at -O2 `-[Relay relay:to:]` sends
        /// `[o put:x at:7]` with x still in d0, nothing writes it, and the
        /// integer layout rendered `put:7 at:?`. A method's encoding says
        /// which v registers hold an argument, and a Swift signature laid out
        /// in registers says the same. A function that shows neither, a C
        /// function or a block, may have been passed a float in any of them:
        /// `putPassed(o, x)` (C, -O2) sends `put:x at:7` with x still in d0,
        /// and the integer layout rendered `put:7 at:?`.
        let ownFloatArgumentRegisters: Int = {
            if let method = function.objcMethod {
                let colons = method.selector.filter { $0 == ":" }.count
                return ObjCArgumentABI.floatRegisterCount(encoding: method.typeEncoding, argumentCount: colons) ?? 0
            }
            if let slots = Self.swiftCallArgumentSlots(
                callee: function.analysisDisplayName, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
                return slots.reduce(0) { total, slot in
                    switch slot.kind {
                    case .floating: total + slot.registers
                    case .aggregate(_, let floats): total + floats
                    case .integer: total
                    }
                }
            }
            return 8
        }()
        /// Whether a call may leave its result in v0: unless its name's
        /// signature or C prototype returns an integer, a pointer or
        /// nothing, or its in-image body never writes v0 or calls out.
        func callMayReturnFloat(_ insn: Instruction) -> Bool {
            if let target = insn.branchTarget, let summary = registerSummaries[target], !summary.mayWriteFloatResult {
                return false
            }
            guard let callee = calleeByAddress[insn.address] else { return true }
            if let result = DisassembledFunction.cPrototype(of: callee)?.result, !isNameTwin(insn.address) {
                return !"iv".contains(result)
            }
            if let result = DisassembledFunction.splitSignature(callee)?.result {
                switch SwiftLowering.of(result, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
                case .oneInteger, .zeroSized: return false
                default: return true
                }
            }
            // Runtime entry points of known arity return an integer, a
            // pointer or nothing.
            return isNameTwin(insn.address) || DisassembledFunction.knownCArity(of: callee) == nil
        }
        func setsFloatingPointArgument(before address: UInt64, integerGap: Bool = true,
                                       receiver: AbstractValue = .unknown) -> Bool {
            guard let callIndex = instructionIndex[address] else { return false }
            var settled = Set<Int>()
            var stored = Set<Int>()
            var index = callIndex
            var reachedEntry = false
            while index > 0, !blockStarts.contains(function.instructions[index].address) {
                index -= 1
                let insn = function.instructions[index]
                // A call writes v0 with its result, if it has one, and that
                // may be the argument: `[o zput:f() at:7]` passes f()'s
                // double in d0 and rendered `zput:7 at:?`.
                if insn.controlFlow == .call {
                    // A send whose receiver is that call's x0 result proves
                    // the call returned in x0, and a C or Objective-C return
                    // is in x registers or v registers, never both: v0 holds
                    // no result of it. `[[F alloc] initWithLimit:3]` then
                    // `setLimit:4` rendered `setLimit:?`. (A Swift callee can
                    // return in both, so only a send counts.)
                    let returnedInX0 = receiver == .callResult(insn.address)
                        && calleeByAddress[insn.address].map {
                            selectorName(callee: $0, arguments: sites[insn.address]?.arguments ?? []) != nil
                        } == true
                    if !returnedInX0, !settled.contains(0), !stored.contains(0), callMayReturnFloat(insn) { return true }
                    break
                }
                if let flow = insn.controlFlow, flow != .sequential { break }
                guard let detail = insn.detail else { break }
                // The write happens after the instruction's reads, so it is
                // settled first.
                for info in detail.operands where info.isWritten {
                    guard case .register(let register) = info.operand, register.kind == .vector,
                          register.number < 8, !settled.contains(register.number)
                    else { continue }
                    settled.insert(register.number)
                    if !stored.contains(register.number) { return true }
                }
                let storesMemory = detail.operands.contains {
                    if case .memory = $0.operand { $0.isWritten } else { false }
                }
                if storesMemory {
                    for info in detail.operands where info.isRead {
                        if case .register(let register) = info.operand, register.kind == .vector,
                           register.number < 8, !settled.contains(register.number) {
                            stored.insert(register.number)
                        }
                    }
                }
                // Every instruction from the entry to the send is
                // straight-line and none of them is a call.
                if index == 0 { reachedEntry = true }
                if settled.count == 8 { break }
            }
            if callIndex == 0 { reachedEntry = true }
            // A float passed through from the entry takes one of the send's
            // argument positions, so the integer layout then leaves an
            // argument register unwritten (`putPassed`: `mov w2, #7` and
            // nothing in x3, `put:x at:7`). When every integer one is set
            // up for the send, a float in v0 would make one of those writes
            // dead.
            return reachedEntry && integerGap
                && (0 ..< min(ownFloatArgumentRegisters, 8)).contains { !settled.contains($0) }
        }

        /// The quoted literal a String's two words spell, when both are known:
        /// a small string's bytes, or a large literal's count and object.
        func swiftStringLiteral(_ low: AbstractValue, _ high: AbstractValue) -> String? {
            guard case .immediate(let first) = low else { return nil }
            if let object = Self.largeStringObjectAddress(high) {
                return resolver.swiftLargeStringLiteral(
                    objectAddress: object, count: Int(first & 0x0000_FFFF_FFFF_FFFF))
            }
            guard case .immediate(let second) = high,
                  let string = ValueTracer.decodeStringSmallString(lo: first, hi: second)
            else { return nil }
            return "\"\(ReferenceResolver.escapedLiteralText(string))\""
        }

        /// A String's two words read from one String field of `self`, as
        /// that field: `ldp x19, x20, [x20, #0x10]` handing a call
        /// `self.name`. Two words of different fields, or of a field of
        /// another type, are no String.
        /// A String's two words that are one call's String result: that call.
        func stringCallResult(_ low: AbstractValue, _ high: AbstractValue) -> UInt64? {
            guard case .callResult(let site) = low, high == .callResultHigh(site) else { return nil }
            return site
        }

        func selfStringField(_ low: AbstractValue, _ high: AbstractValue) -> String? {
            guard case .selfFieldValue(let offset) = low, high == .selfFieldValue(offset: offset + 8),
                  case .success(.whole(let name, let type))? = fieldMap?.lookup(offset: offset, bytes: 16),
                  Self.twoWordStringMangledTypes.contains(type)
            else { return nil }
            return fieldPath(name)
        }

        /// A receiver's physical footprint is not a whole String expression.
        /// Validate both words before sanitizing a call-result high word away.
        func stringReceiver(_ raw: [AbstractValue]) -> AbstractValue {
            guard raw.count == 2 else { return .unknown }
            if let site = stringCallResult(raw[0], raw[1]),
               calleeByAddress[site].flatMap({ Self.swiftReturnTypeName(forDemangledName: $0) }) == "Swift.String" {
                return .aggregate(raw)
            }
            let words = raw.map(sanitizeValue)
            return swiftStringLiteral(words[0], words[1]) != nil || selfStringField(words[0], words[1]) != nil
                ? .aggregate(words) : .unknown
        }

        /// A whole GPR expression, rather than a whole source value whose
        /// first word happened to be copied here. Width alone also cannot
        /// turn a Double field into an integer expression.
        func isWholeIntegerReceiverWord(_ value: AbstractValue, depth: Int = 0) -> Bool {
            guard depth < 8 else { return false }
            func integerField(_ map: FieldMap?, offset: Int) -> Bool {
                guard let map, let field = map.fields.first(where: { $0.offset == offset }), field.bytes <= 8,
                      let type = map.fieldTypeNames[field.name]
                else { return false }
                return SwiftLowering.of(type, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) == .oneInteger
            }
            switch value {
            case .callResult(let site):
                return calleeByAddress[site].map {
                    Self.callResultBank(of: $0, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, fieldMaps: typeFieldMaps, cache: callResultBanks) == .integer
                } ?? false
            case .callResultHigh, .aggregate, .arrayLiteral, .indirectCallResultWord:
                return false
            case .selfFieldValue(let offset):
                guard let widths = selfFieldReadWidths[offset], widths.count == 1, let width = widths.first,
                      let fieldMap, case .success(.whole) = fieldMap.lookup(offset: offset, bytes: width)
                else { return false }
                return integerField(fieldMap, offset: offset)
            case .argumentField(let argument, let offset):
                return integerField(argumentFieldMaps[argument] ?? classArgumentFieldMaps[argument], offset: offset)
            case .binary(_, let lhs, let rhs):
                return isWholeIntegerReceiverWord(lhs, depth: depth + 1) && isWholeIntegerReceiverWord(rhs, depth: depth + 1)
            case .select(let condition, let whenTrue, let whenFalse):
                return isWholeIntegerReceiverWord(condition, depth: depth + 1)
                    && isWholeIntegerReceiverWord(whenTrue, depth: depth + 1)
                    && isWholeIntegerReceiverWord(whenFalse, depth: depth + 1)
            case .unary(let op, let operand):
                switch op {
                case .negate, .bitwiseNot, .byteSwap, .leadingZeros, .leadingSignBits, .bitReverse:
                    return isWholeIntegerReceiverWord(operand, depth: depth + 1)
                default:
                    // FP conversions need a separate operand-bank proof.
                    return false
                }
            default:
                return true
            }
        }

        /// A spelling without its named ABI binding cannot borrow the library
        /// declaration, including when the matching name comes from an import.
        var nameTwinResults: [UInt64: Bool] = [:]
        func isNameTwin(_ address: UInt64) -> Bool {
            if let result = nameTwinResults[address] { return result }
            let result = unprovenARCSites.contains(address) || calleeByAddress[address].map { callee in
                return !namedABISites.contains(address)
                    && (DisassembledFunction.knownCArity(of: callee) != nil
                        || DisassembledFunction.cPrototype(of: callee) != nil
                        || Self.cFormatVariadics[callee] != nil
                        || (callTargets[address] != nil && DisassembledFunction.knownArityNameMayHaveTwin(callee)))
                    && DisassembledFunction.knownLanguageArity(of: callee) == nil
            } == true
            nameTwinResults[address] = result
            return result
        }
        func isRuntimeNoise(_ callee: String, at address: UInt64) -> Bool {
            !unprovenARCSites.contains(address) && DisassembledFunction.isRuntimeNoise(callee)
        }

        var argumentsByAddress: [UInt64: [AbstractValue]] = [:]
        /// Parameter types of the sites laid out from a signature.
        var laidOutTypes: [UInt64: [String]] = [:]
        var cIntegerArgumentSites: Set<UInt64> = []
        var swiftIntegerArgumentSites: Set<UInt64> = []
        /// Variadic sends whose variadic argument count is not provable: their
        /// fixed arguments render, followed by `…`.
        var unprovenVariadicSites: Set<UInt64> = []
        // In address order: each site records an `abi.argument-layout`
        // probe event, and Dictionary order changes with every process.
        for (address, site) in sites.sorted(by: { $0.key < $1.key }) {
            let hasAsyncIsolationPrefix = Self.hasUnprovenAsyncIsolationPrefix(
                callee: calleeByAddress[address], target: callTargets[address], index: asyncIndex)
            let asyncSignature = hasAsyncIsolationPrefix ? calleeByAddress[address].flatMap {
                DisassembledFunction.splitSignature(layoutName(at: address, callee: $0))
            } : nil
            var values = hasAsyncIsolationPrefix ? Self.asyncIntegerArgumentConsensus(site.arguments) : site.arguments
            // Which layout decided this site's arguments. `positional` (the
            // registers as the call found them, trimmed of trailing unknowns)
            // is the one stale values have historically come through.
            var strategy = "positional"
            defer {
                Probe.record(.argumentLayout, at: address, [
                    "strategy": .label(strategy), "callee": .name(calleeByAddress[address] ?? "?"),
                    "count": .int(argumentsByAddress[address]?.count ?? 0),
                ])
            }
            // A dropped typed-error layout has no proven argument order or
            // arity. Do not retry its printed declaration, body reads or raw
            // register positions; use the existing explicit unknown tail.
            if unprovenTypedErrorSites.contains(address) {
                argumentsByAddress[address] = []
                unprovenVariadicSites.insert(address)
                strategy = "unproven-arity"
                continue
            }
            // A validated Go stack-growth entry takes runtime registers and
            // spills, not source arguments. Neither MAY reads nor an absent
            // body widens its zero-formal contract. Other Go entries keep
            // their existing unresolved source layouts.
            if goNoSourceArgumentSites.contains(address) {
                argumentsByAddress[address] = []
                strategy = "go-stack-growth"
                continue
            }
            // `swift_willThrow(SWIFT_CONTEXT void *, SWIFT_ERROR_RESULT
            // SwiftError **)` (swift/include/swift/Runtime/Error.h:71) takes
            // the thrown error in x21 and nothing in x0. Rendering x0 printed
            // a stale register as the thrown value (`swift_willThrow(0)`, 105
            // times in SwiftData); the error box is x21's.
            // That is the library's function. The provider table has no
            // row for the name, so no binding can be asked; a call that
            // reaches a function of this image is not it, and takes what
            // its own body reads. One that reads x0, called with x21
            // holding another value, read `swift_willThrow(arg1)` for a
            // call given arg0.
            if calleeByAddress[address] == "swift_willThrow", callTargets[address] == nil {
                values = site.errorValue == .unknown ? [] : [site.errorValue]
                strategy = "will-throw"
            }
            // `objc_retain_xN` takes the object in xN, nothing in x0: a
            // Swift method's `objc_retain_x20` read `args(arg0)`, x0's
            // value, where it retains `self`.
            if let callee = calleeByAddress[address], ValueTracer.retainedRegister(callee) != nil {
                argumentsByAddress[address] = [sanitizeValue(site.retainedValue)]
                strategy = "retained-register"
                continue
            }
            // A getter that takes no explicit argument shows none, whatever
            // x0 held: `static DispatchQoS.unspecified.getter(r0)` was a stale
            // register (55 static getters in one app).
            // A witness call's getter is its requirement's dispatch thunk's.
            if let callee = witnessLayoutNames[address] ?? calleeByAddress[address],
               Self.getterTakesNoArguments(callee, classTypeIndex: classTypeIndex) {
                argumentsByAddress[address] = []
                strategy = "no-parameters"
                continue
            }
            // A String's instance getter takes nothing but `self`, its two
            // words in x0 and x1: a later register is whatever the caller
            // left, and `takeTwo(_: String, _: Int)` read
            // `String.utf8.getter(?, ?, arg1)` with its Int still in x2.
            if let callee = calleeByAddress[address], Self.isStringInstanceGetter(callee) {
                argumentsByAddress[address] = (0 ..< 2).map { $0 < values.count ? sanitizeValue(values[$0]) : .unknown }
                strategy = "string-getter"
                continue
            }
            // The receiver type of an instance property getter called with no
            // `self` in x20, parsed once for the four layouts below.
            let getterReceiver: String? = {
                guard selfValueBySite[address] == nil, let callee = calleeByAddress[address],
                      callee.contains(".getter"),
                      let property = DisassembledFunction.swiftAccessorProperty(callee), property.isGetter,
                      let accessor = callee.range(of: ".\(property.property).getter")
                else { return nil }
                return String(callee[..<accessor.lowerBound])
            }()
            // A value type's instance getter takes no formal parameter: its
            // registers from x0 are `self`'s words, as many as the type
            // lowers to, and nothing after them. Positional, `Pair(a: x,
            // b: 4).total` read `Pair.total.getter(arg0, 4)`, a getter with
            // two arguments. It renders `total.getter(self: (arg0, 4))`.
            // Only when the site has no `self` in x20: a witness through an
            // existential, or a struct passed by address (`VersionTuple.
            // normalized.getter(self: local_80)`), takes it there.
            if let receiver = getterReceiver, let callee = calleeByAddress[address],
               !callee.hasPrefix("static "), !callee.contains(".subscript"),
               classTypeIndex.isValueType(receiver),
               typeFieldMaps[receiver]?.isGeneric == false,
               let words = SwiftLowering.aggregateRegisters(of: receiver, fieldMaps: typeFieldMaps,
                                                            enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex),
               words.floats == 0, (1...4).contains(words.integers) {
                let own = (0 ..< words.integers).map { $0 < values.count ? sanitizeValue(values[$0]) : .unknown }
                let value: AbstractValue = own.count == 1 ? own[0] : .aggregate(own)
                selfValueBySite[address] = value
                valueSelfBySite[address] = value
                argumentsByAddress[address] = []
                strategy = "value-getter-self"
                continue
            }
            // A possibly resilient receiver is passed by address in x20,
            // and the getter takes nothing else. With no value tracked
            // there the receiver is unknown, not absent: `getter(self: ?)`.
            if let receiver = getterReceiver, let callee = calleeByAddress[address],
               !callee.hasPrefix("static "), !callee.contains(".subscript"),
               typeFieldMaps[receiver]?.mayBeResilient == true {
                selfValueBySite[address] = .unknown
                argumentsByAddress[address] = []
                strategy = "resilient-getter-self"
                continue
            }
            // An instance getter of a type that is one floating-point
            // register takes its `self` there and nothing in the
            // integer registers, which still hold the caller's own formals
            // or an earlier call's result: at -Onone
            // `Float.bitPattern.getter` read `getter(arg1, arg2)`, then
            // `getter(r0)`. It shows no argument, and its receiver, which
            // this layout does not read from v0, is unknown.
            // A static getter never gets here: it shows no parameters above.
            // Nor does a getter or subscript an extension adds: its receiver
            // is spelled `(extension in M):Swift.Float`, which is no scalar
            // the lowering knows.
            if let receiver = getterReceiver,
               SwiftLowering.of(receiver, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) == .oneFloat {
                selfValueBySite[address] = .unknown
                strategy = "float-getter-self"
                continue
            }
            // An instance getter of a frozen fixed-width integer takes its
            // `self` in x0 and nothing after it: `Int.hashValue.getter` at
            // -Onone read `getter(arg0, arg1)`, the caller's second formal
            // still in x1.
            if let receiver = getterReceiver, SwiftLowering.fixedWidthIntegers.contains(receiver) {
                let value = values.first.map(sanitizeValue) ?? .unknown
                selfValueBySite[address] = value
                strategy = "integer-getter-self"
                continue
            }
            // A Swift callee gets exactly its declared parameters. Async GP
            // slots use only facts common to both candidate prefixes; FP
            // slots keep their independent bank. No trailing trim hides arity.
            // A String's two words are one argument, kept only as a literal
            // both words spell: a known first word over an unknown second is
            // not that String. Read one register per word, `takeTwo(_: String,
            // _: Int)` with nothing tracked rendered `takeTwo()`, and with 7
            // in x2 `takeTwo(?, ?, 7)`.
            let swiftLayout: SwiftArgumentLayout? = calleeByAddress[address].flatMap {
                Self.swiftCallArgumentLayout(
                    callee: layoutName(at: address, callee: $0),
                    enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, fieldMaps: typeFieldMaps)
            }
            let swiftSlots = swiftLayout?.slots
            let cLayout = hasAsyncIsolationPrefix || swiftSlots != nil || isNameTwin(address)
                ? nil : calleeByAddress[address].flatMap { Self.cPrototypeLayout(callee: $0) }
            // A value type's method takes its formal parameters from x0 too,
            // and then, unless it is mutating (`self` by address in x20),
            // `self`'s words: which, its name does not say. The formal
            // parameters are laid out and the registers after them kept as
            // found. `String.append(_:)` with an untracked argument read
            // `append(self: s)`, and with a small literal `append(10,
            // 0xe100000000000000)`.
            // A formal it cannot place (a struct, a parameter past x7) and
            // every one after it are `?`, and then where `self`'s words start
            // is unknown too, so nothing after them is shown.
            let leadingLayout = swiftSlots == nil && cLayout == nil
                ? calleeByAddress[address].flatMap {
                    Self.swiftCallArgumentLayout(
                        callee: layoutName(at: address, callee: $0),
                        enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, anyContext: true, fieldMaps: typeFieldMaps)
                }
                : nil
            let leadingSlots = leadingLayout?.slots
            /// Whether a call's v0 is its whole result: a `float` or `double`
            /// its declaration proves. A struct comes back in several v
            /// registers, so a later argument holding one of them is a part
            /// of it: Terminal's `NSOffsetRect(r, frame.origin.x,
            /// frame.origin.y)` after `frame = [? rect]` read
            /// `NSOffsetRect(?, r0, ?)`.
            func returnsOneFloat(_ site: UInt64) -> Bool {
                guard let callee = calleeByAddress[site] else { return false }
                if !isNameTwin(site), let result = DisassembledFunction.cPrototype(of: callee)?.result {
                    return result == "f" || result == "d"
                }
                if let type = Self.swiftReturnTypeName(ofDemangled: callee) {
                    return ["Swift.Double", "Swift.Float", "Swift.Float64", "Swift.Float32",
                            "Swift.CGFloat", "CoreGraphics.CGFloat"].contains(type)
                }
                if callee.hasPrefix("objc_msgSend$"), let objcIndex {
                    let selector = String(callee.dropFirst("objc_msgSend$".count))
                    if sites[site]?.arguments.first == .selfPointer, let method = function.objcMethod,
                       let declared = objcIndex.selectorReturnsOneFloat(
                           selector, className: method.className, isClassMethod: method.isClassMethod) {
                        return declared
                    }
                    return objcIndex.selectorReturnsOneFloat(selector)
                }
                return false
            }
            /// Whether every call result a float value is built from is that
            /// call's whole result. Below a conversion the operand is an
            /// integer register's, which this does not judge.
            func holdsWholeResults(_ value: AbstractValue, depth: Int = 0) -> Bool {
                guard depth < 8 else { return false }
                switch value {
                case .callResult(let site): return returnsOneFloat(site)
                case .binary(_, let lhs, let rhs):
                    return holdsWholeResults(lhs, depth: depth + 1) && holdsWholeResults(rhs, depth: depth + 1)
                case .unary(.toFloat, _), .unary(.unsignedToFloat, _): return true
                case .unary(.floatResult, let operand): return holdsWholeResults(operand, depth: depth)
                case .unary(_, let operand): return holdsWholeResults(operand, depth: depth + 1)
                case .select(let condition, let whenTrue, let whenFalse):
                    return holdsWholeResults(condition, depth: depth + 1) && holdsWholeResults(whenTrue, depth: depth + 1)
                        && holdsWholeResults(whenFalse, depth: depth + 1)
                default: return true
                }
            }
            if let slots = swiftSlots ?? cLayout?.slots ?? leadingSlots {
                var integer = 0, floating = 0
                let laidOut: [AbstractValue] = slots.map { slot in
                    switch slot.kind {
                    case .integer:
                        defer { integer += slot.registers }
                        var raw = (integer ..< integer + slot.registers).map {
                            $0 < values.count ? values[$0] : AbstractValue.unknown
                        }
                        // A String that began in x7: its second word is
                        // the first stack word.
                        if slot.registers == 1, Self.twoWordStringTypes.contains(slot.type) {
                            raw.append(site.stackArguments.first ?? .unknown)
                        }
                        let words = raw.map(sanitizeValue)
                        if let payload = Self.optionalScalarPayload(ofParameterType: slot.type) {
                            return Self.optionalScalarArgument(words, payloadBytes: payload.bytes)
                        }
                        // A StaticString is its text when its first word
                        // points at it; a scalar or anything else is `?`.
                        if slot.type == "Swift.StaticString" {
                            if case .address = words[0] { return words[0] }
                            return .unknown
                        }
                        // A metatype is metadata: a static address, a load of
                        // one, or an accessor's result. Anything else in its
                        // register was not set up for it: `describe(Int.self,
                        // k)`, whose callee ignores `t`, leaves `k` in x0.
                        if slot.type.hasSuffix(".Type") {
                            switch words[0] {
                            case .address, .loaded, .callResult: return words[0]
                            default: return .unknown
                            }
                        }
                        if words.count == 2 {
                            if let site = stringCallResult(raw[0], raw[1]) {
                                return .aggregate([.callResult(site), .callResultHigh(site)])
                            }
                            return swiftStringLiteral(words[0], words[1]) != nil
                                || selfStringField(words[0], words[1]) != nil ? .aggregate(words) : .unknown
                        }
                        return words[0]
                    case .aggregate(let x, let v):
                        // A struct's registers: its value is not one of them.
                        integer += x
                        floating += v
                        return .unknown
                    case .floating:
                        defer { floating += slot.registers }
                        // An HFA argument spans its registers; it renders `?`.
                        guard slot.registers == 1, floating < site.floatArguments.count else { return .unknown }
                        let value = site.floatArguments[floating]
                        return cLayout == nil || holdsWholeResults(value) ? value : .unknown
                    }
                }
                var unplaced = Array(repeating: AbstractValue.unknown,
                                     count: cLayout?.unplaced ?? swiftLayout?.unplaced ?? leadingLayout?.unplaced ?? 0)
                var unplacedTypes = Array(repeating: "", count: unplaced.count)
                if !hasAsyncIsolationPrefix, cLayout == nil, let swiftLayout, !swiftLayout.stack.isEmpty {
                    let stackWords = Self.stackParameterWords(
                        swiftLayout, stackArguments: site.stackArguments, widths: site.stackArgumentWidths,
                        packed: site.packedStackArguments)
                    unplaced = zip(swiftLayout.stack, stackWords).map { parameter, words in
                        guard let words = words?.map(sanitizeValue) else { return .unknown }
                        switch parameter.type {
                        case "Swift.StaticString":
                            if case .address = words[0] { return words[0] }
                            return .unknown
                        case _ where words.count == 2:
                            return swiftStringLiteral(words[0], words[1]) != nil ? .aggregate(words) : .unknown
                        default:
                            return words[0]
                        }
                    }
                    // Preserve a narrow formal's view only for an exact word
                    // the existing stack placement already recovered. This
                    // neither places a new argument nor types other stack roles.
                    unplacedTypes = zip(swiftLayout.stack, stackWords).map { parameter, words in
                        let type = TypeInference.classify(parameter.type)
                        guard let words, words.count == 1, sanitizeValue(words[0]) != .unknown,
                              type.category == .integer, [8, 16, 32].contains(type.width ?? 0)
                        else { return "" }
                        return parameter.type
                    }
                }
                var following: [AbstractValue] = []
                var followingTypes: [String] = []
                if leadingSlots != nil {
                    // The registers after the formal parameters are `self`'s
                    // words only for a non-mutating method. A call whose
                    // `self` is proven in x20 is mutating, and what follows is
                    // whatever the caller still held: `append(self: arg0, ?,
                    // arg2, arg3, arg4)` for a one-String `append(_:)`.
                    // A generic method's generic metadata and witness tables
                    // follow `self`, so its registers past the formals are
                    // not `self`'s words alone: `nestedContainer<A where
                    // A1: …>(0x46910, local_448, <metadata>, 0x46910)`.
                    let isGeneric = calleeByAddress[address].map {
                        DisassembledFunction.splitSignature($0).map { signature in
                            DisassembledFunction.outermostArgumentListRange(of: signature.head).map {
                                signature.head[..<$0.lowerBound].contains("<")
                            } ?? true
                        } ?? true
                    } ?? true
                    // When the receiver's own registers are known and any of
                    // them is a v register, no x register after the formals
                    // is all of `self`: `ABIVec2.dot(_:)` takes
                    // `self`'s two Doubles in d2 and d3, and read `dot(?,
                    // sub_…())`, a stale x0 as `self`.
                    let receiver = calleeByAddress[address].flatMap(Self.valueMethodReceiver).flatMap {
                        SwiftLowering.directAggregateRegisters(of: $0, fieldMaps: typeFieldMaps,
                                                         enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex)
                    }
                    let receiverSummary = callTargets[address].flatMap { registerSummaries[$0] }
                    let hasContextRole = receiverSummary.map { $0.provenEntryRegisterReads & (1 << 20) != 0 } ?? false
                    if selfValueBySite[address] == nil, !hasContextRole, leadingLayout?.unplaced == 0, !isGeneric {
                        if importedStringReceiverSites.contains(address), integer == 2 {
                            let raw = (integer ..< integer + 2).map { $0 < values.count ? values[$0] : .unknown }
                            following = [stringReceiver(raw)]
                            followingTypes = ["Swift.String"]
                        } else if let summary = receiverSummary, let receiver, receiver.floats == 0,
                                  receiver.integers > 0, integer + receiver.integers <= 8,
                                  (integer ..< integer + receiver.integers).allSatisfy({ summary.provenEntryRegisterReads & (1 << $0) != 0 }) {
                            // The exact ordinary inputs must be positively
                            // read, irrespective of legacy MAY-x20 analysis.
                            // An unchanged entry value is still a real input.
                            following = (integer ..< integer + receiver.integers).map {
                                $0 < values.count && isWholeIntegerReceiverWord(values[$0]) ? sanitizeValue(values[$0]) : .unknown
                            }
                            followingTypes = following.map { _ in "" }
                        } else if let summary = receiverSummary, let receiver, receiver.integers == 0,
                                  receiver.floats > 0, floating + receiver.floats <= 8,
                                  (floating ..< floating + receiver.floats).allSatisfy({ summary.provenFloatArgumentReads.contains($0) }) {
                            // A struct of floating-point fields takes its self
                            // in the v registers after the float formals:
                            // `P(x: 3.5, y: 4.25).length()` is `fmov d0, #3.5;
                            // fmov d1, #4.25; b P.length`, and read `length()`.
                            // A constant renders as the float its bits spell, at
                            // the width the body reads it.
                            let words = (floating ..< floating + receiver.floats).map { index -> AbstractValue in
                                guard index < site.floatArguments.count else { return .unknown }
                                let value = sanitizeValue(site.floatArguments[index])
                                guard let bits = summary.floatArgumentWidths[index] else { return .unknown }
                                return ValueTracer.floatOperand(value, bits: bits)
                            }
                            let value: AbstractValue = words.count == 1 ? words[0] : .aggregate(words)
                            selfValueBySite[address] = value
                            valueSelfBySite[address] = value
                        } else if receiverSummary != nil, receiver == nil || receiver?.floats ?? 0 > 0 {
                            // A receiver whose words are not all known here (a
                            // payload enum, a struct mixing integer and float
                            // fields): its self still travels with the call.
                            // Dropped, `E.pair(301, 302).tag(303)` read
                            // `E.tag(303)`, a call with no receiver. Only for
                            // an in-image callee whose body was summarized: an
                            // imported mutating method (string interpolation's
                            // `appendLiteral`) takes self in x20, not here.
                            selfValueBySite[address] = .unknown
                            valueSelfBySite[address] = .unknown
                        }
                    }
                }
                // Those words are the receiver, not more arguments: listed
                // after the formals, `Pair(a: 3, b: 4).scaled(k)` read
                // `Pair.scaled(arg0, 3, 4)`, a one-parameter method with
                // three. They render as its `self`, `scaled(self: (3, 4),
                // arg0)`, as a class method's `self` in x20 does.
                // They are `self` only when the receiver's type lowers to
                // exactly that many integer words: a method of a generic type
                // (`Array._endMutation()`) takes the type's metadata there,
                // which is no `self`.
                let selfWords = calleeByAddress[address].flatMap(Self.valueMethodReceiver).flatMap { receiver in
                    typeFieldMaps[receiver]?.isGeneric == false
                        ? SwiftLowering.aggregateRegisters(of: receiver, fieldMaps: typeFieldMaps,
                                                           enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex)
                        : nil
                }.flatMap { $0.floats == 0 ? $0.integers : nil }
                if !following.isEmpty, let selfWords, following.count <= selfWords {
                    let value: AbstractValue = following.count == 1 ? following[0] : .aggregate(following)
                    selfValueBySite[address] = value
                    valueSelfBySite[address] = value
                    following = []
                    followingTypes = []
                }
                if !(laidOut + unplaced + following).isEmpty {
                    argumentsByAddress[address] = (laidOut + unplaced).map(sanitizeValue) + following
                    laidOutTypes[address] = slots.map(\.type) + unplacedTypes + followingTypes
                    if cLayout != nil { cIntegerArgumentSites.insert(address) }
                    else { swiftIntegerArgumentSites.insert(address) }
                }
                strategy = hasAsyncIsolationPrefix ? "async-signature-consensus"
                    : leadingSlots != nil ? "swift-leading" : cLayout == nil ? "swift-signature" : "c-declaration"
                continue
            }
            // An unplaced async signature must not retry a body's physical
            // register count as source arity: that includes hidden isolation
            // words. Keep a proved source count, or an explicit unknown tail.
            if hasAsyncIsolationPrefix {
                if let callee = calleeByAddress[address], Self.signatureSpecializationKeepsLayout(callee),
                   !DisassembledFunction.isLocalFunctionName(callee), !unprovenGenericLayoutSites.contains(address),
                   let signature = asyncSignature,
                   let range = DisassembledFunction.outermostArgumentListRange(of: signature.head) {
                    let parameters = DisassembledFunction.splitTopLevelArguments(signature.head[range])
                        .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                    argumentsByAddress[address] = parameters.map { _ in .unknown }
                } else {
                    argumentsByAddress[address] = []
                    unprovenVariadicSites.insert(address)
                }
                strategy = "async-unplaced"
                continue
            }
            // A witness call whose requirement's parameters this cannot
            // place takes nothing it can show: its x0 and x1 may be the
            // requirement's Self metadata and witness table, so they are not
            // read by position. Its arguments render as `…`.
            if witnessLayoutNames[address] != nil {
                argumentsByAddress[address] = []
                unprovenVariadicSites.insert(address)
                strategy = "witness-unplaced"
                continue
            }
            // A witness of a generic parameter named by its requirement's
            // index and kind alone has no signature to lay it out. It takes
            // its formals, then Self's metadata and Self's witness table
            // (lib/IRGen/GenProto.cpp, expandTrailingWitnessSignature), so
            // where the call passes that pair, the general registers before
            // it are the formals and the pair is no source argument:
            // `u.n()` read `witness for B(type metadata for B, ?)`. A getter
            // takes nothing more; any other kind may take floating-point
            // formals no register here counts, so its list ends in `…`.
            if let callee = calleeByAddress[address], let shape = Self.genericShapeWitness(callee) {
                let pair = Self.trailingWitnessPair(in: values, subject: shape.subject)
                argumentsByAddress[address] = pair.map { values[..<$0].map(sanitizeValue) } ?? []
                if pair == nil || shape.kind != "getter" { unprovenVariadicSites.insert(address) }
                strategy = pair == nil ? "witness-unplaced" : "witness-shape"
                continue
            }
            // A witness of a class-bound existential argument is named only
            // where the call passes `swift_getObjectType(object)` and the
            // argument's table last (`classBoundExistentialWitnessCall`):
            // Self's metadata and Self's witness table, as above, and no
            // source argument. `p.name()` read `Named.name() witness for
            // arg0(swift_getObjectType(arg0))`, an argument for a
            // requirement that takes none. The registers before the pair
            // are the formals. A getter, or a requirement whose name shows
            // an empty parameter list, takes nothing more; any other may
            // take floating-point formals no register here counts.
            if let callee = calleeByAddress[address],
               let subject = Self.existentialWitnessSubject(callee),
               let table = values.lastIndex(of: .existentialWitnessTable(argument: subject.argument)), table > 0 {
                // The name is given only when the metadata is directly
                // before the table.
                argumentsByAddress[address] = values[..<(table - 1)].map(sanitizeValue)
                if !subject.takesNoMore { unprovenVariadicSites.insert(address) }
                strategy = "witness-existential"
                continue
            }
            // A runtime entry point of known C arity takes exactly its
            // parameters, unknown ones as `?`: with the trailing trim,
            // `memcpy` whose operands were all unknown read `memcpy()`, a
            // call that takes nothing.
            if let callee = calleeByAddress[address], let arity = DisassembledFunction.knownCArity(of: callee),
               callee != "swift_willThrow", !isNameTwin(address) {
                argumentsByAddress[address] = (0..<arity).map { $0 < values.count ? sanitizeValue(values[$0]) : .unknown }
                strategy = "c-arity"
                continue
            }
            // A C printf-family call passes its variadic arguments on the stack
            // (Apple arm64), one 8-byte slot each, in format order: x1 at the
            // call is scratch. `printf("%ld\n", x)` rendered `printf(0x534)`,
            // dropping x, and a stale x1 could read as the first value. The
            // count comes from the format's own bytes; an unreadable format
            // shows the fixed arguments, then `…`. An in-image function with
            // such a name is no evidence for that layout: `printf(long, long)`
            // rendered `printf(?, …)` for `printf(x, 4)`.
            if let callee = calleeByAddress[address], !isNameTwin(address),
               let variadic = Self.cFormatVariadics[callee] ?? Self.cFormatVariadics[Self.stripLeadingUnderscore(callee)] {
                let fixed = (0 ..< variadic.fixed).map { $0 < values.count ? values[$0] : AbstractValue.unknown }
                var kinds: [DisassembledFunction.MessageSend.FormatArgumentKind]?
                var formatText: String?
                if case .address(let format) = fixed[variadic.format] {
                    formatText = resolver.cfString(at: format)
                        ?? ReferenceResolver.rawCString(at: format, in: resolver.machO, ranges: resolver.fileRanges)
                            .map { "\"\($0)\"" }
                    kinds = formatText.flatMap(DisassembledFunction.MessageSend.formatArgumentKinds)
                }
                if let kinds {
                    let variadicValues = (0 ..< kinds.count).map {
                        $0 < site.stackArguments.count ? sanitizeValue(site.stackArguments[$0]) : AbstractValue.unknown
                    }
                    argumentsByAddress[address] = fixed.map(sanitizeValue) + variadicValues
                    // A Double's slot by its stored bits, an integer's by its
                    // conversion: `printf("%d", -1)` read `printf(…, 0xffffffff)`.
                    let doubles = Self.formatSlotTypes(kinds, values: variadicValues, storedBytes: site.stackArgumentWidths)
                    let integers = formatText.flatMap(DisassembledFunction.MessageSend.formatIntegerTypes)
                    let types = (0 ..< kinds.count).map { index -> String in
                        let double = doubles.map { $0[index] } ?? ""
                        return double.isEmpty ? integers.map { index < $0.count ? $0[index] : "" } ?? "" : double
                    }
                    if types.contains(where: { !$0.isEmpty }) {
                        laidOutTypes[address] = Array(repeating: "", count: fixed.count) + types
                    }
                    strategy = "c-format"
                } else {
                    argumentsByAddress[address] = fixed.map(sanitizeValue)
                    unprovenVariadicSites.insert(address)
                    strategy = "c-format-unread"
                }
                continue
            }
            // A declared variadic with no format (`int open(const char *, int,
            // ...)`): Apple arm64 passes the fixed arguments in registers and
            // every variadic one on the stack, so the fixed ones render from
            // their registers at their declared widths, then `…`. It read
            // `open(…)` with x0 and w1 set just before the call. Only integer
            // fixed parameters; an in-image twin is no evidence for the layout.
            if let callee = calleeByAddress[address], !isNameTwin(address),
               let prototype = DisassembledFunction.cPrototype(of: callee), prototype.isVariadic,
               prototype.parameters.count <= 8 {
                let types = prototype.parameters.compactMap { DisassembledFunction.cIntegerParameterTypes[$0] }
                if types.count == prototype.parameters.count {
                    argumentsByAddress[address] = (0 ..< types.count).map {
                        $0 < values.count ? sanitizeValue(values[$0]) : .unknown
                    }
                    laidOutTypes[address] = types
                    cIntegerArgumentSites.insert(address)
                    unprovenVariadicSites.insert(address)
                    strategy = "c-variadic"
                    continue
                }
            }
            // A format selector's variadic arguments are exactly its format's
            // conversions, one stack slot each: `?` where a slot is unknown,
            // none dropped as trailing unknowns, no stale x3–x7 before them.
            if let callee = calleeByAddress[address],
               let selector = selectorName(callee: callee, arguments: values),
               isVariadicObjCSelector(selector), selector.hasSuffix("Format:") {
                let fixed = 2 + selector.filter { $0 == ":" }.count
                if fixed <= 8, values.count >= fixed,
                   case .address(let formatAddress) = values[fixed - 1],
                   let literal = resolver.name(at: formatAddress),
                   let kinds = DisassembledFunction.MessageSend.formatArgumentKinds(literal) {
                    let variadic = (0 ..< kinds.count).map {
                        $0 < site.stackArguments.count ? sanitizeValue(site.stackArguments[$0]) : .unknown
                    }
                    argumentsByAddress[address] = Array(values.prefix(fixed)).map(sanitizeValue) + variadic
                    if let types = Self.formatSlotTypes(kinds, values: variadic, storedBytes: site.stackArgumentWidths) {
                        laidOutTypes[address] = Array(repeating: "", count: fixed) + types
                    }
                    strategy = "objc-format"
                    continue
                }
            }
            // A message send's explicit arguments follow its declared signature
            // across the x and v banks: a `double` argument is in d0, and the
            // integer after it in x2, not x3. Positionally, `[self
            // setAlpha:0.5]` showed whatever x2 held. For a send to self the
            // declaration of self's class is used when every implementation in
            // the image agrees; for a receiver of unknown class, a selector that
            // some implementation takes floats for shows its arguments as `?`.
            // (Recovered from the pre-merge stash 983aa25.)
            if let objcIndex, let callee = calleeByAddress[address],
               let selector = selectorName(callee: callee, arguments: values),
               !isVariadicObjCSelector(selector) {
                let receiver = values.first ?? .unknown
                let selectorValue = values.count > 1 ? values[1] : .unknown
                let colons = selector.filter { $0 == ":" }.count
                // The receiver's class: self's, or a typed ivar's (`@"Target"`).
                let receiverClass: (name: String, isClass: Bool)? = {
                    if receiver == .selfPointer, let method = function.objcMethod {
                        return (method.className, method.isClassMethod)
                    }
                    guard objcFieldSyntax, case .selfFieldValue(let offset) = receiver, let fieldMap,
                          case .success(.whole(_, let encoding)) = fieldMap.lookup(offset: offset, bytes: 8),
                          encoding.hasPrefix("@\""), encoding.hasSuffix("\""), encoding.count > 3
                    else { return nil }
                    let name = String(encoding.dropFirst(2).dropLast())
                    guard !name.isEmpty, !name.contains("<"), !name.contains("\"") else { return nil }
                    return (name, false)
                }()
                let signature: ObjCMetadataIndex.OutgoingSignature = receiverClass.map {
                    objcIndex.outgoingSignature(selector: selector, className: $0.name, isClassMethod: $0.isClass)
                } ?? .unavailable
                switch signature {
                case .known(let encoding, let types):
                    var explicit = Array(repeating: AbstractValue.unknown, count: types.count)
                    let locations = ObjCArgumentABI.locations(encoding: encoding, argumentCount: types.count)
                    let stackWidths = ObjCArgumentABI.stackSlotWidths(encoding: encoding, argumentCount: types.count)
                    // Struct arguments on the stack count too: a store that
                    // runs into one is not the argument before it alone.
                    let stackStarts = ObjCArgumentABI.stackArgumentStarts(encoding: encoding, argumentCount: types.count)
                    for (location, argument) in locations {
                        if location.hasPrefix("x"), let register = Int(location.dropFirst()) {
                            explicit[argument] = register < values.count ? values[register] : .unknown
                        } else if location.hasPrefix("v"), let register = Int(location.dropFirst()) {
                            explicit[argument] = register < site.floatArguments.count ? site.floatArguments[register] : .unknown
                        } else if location.hasPrefix("stack@"), let offset = Int(location.dropFirst("stack@".count)),
                                  offset % 8 == 0, offset / 8 < site.stackArgumentWidths.count,
                                  let bytes = stackWidths[location] {
                            guard ObjCArgumentABI.storeHoldsOnlyArgument(
                                at: offset, bytes: bytes, storedBytes: site.stackArgumentWidths[offset / 8],
                                stackStarts: stackStarts)
                            else { continue }
                            explicit[argument] = site.stackArguments[offset / 8]
                        }
                    }
                    argumentsByAddress[address] = ([receiver, selectorValue] + explicit).map(sanitizeValue)
                    laidOutTypes[address] = ["", ""] + types.map { type in
                        switch type {
                        case "f": "Swift.Float"
                        case "d", "D": "Swift.Double"
                        case "B": "Swift.Bool"
                        default: ""
                        }
                    }
                    strategy = "objc-signature"
                    continue
                case .declined:
                    argumentsByAddress[address] = ([receiver, selectorValue]
                        + Array(repeating: AbstractValue.unknown, count: colons)).map(sanitizeValue)
                    strategy = "objc-signature-disputed"
                    continue
                case .unavailable:
                    // A receiver whose class does not declare the selector
                    // inherits or forwards it, so the image's
                    // implementations are evidence for it as well:
                    // `[self span:r count:5]` from a subclass that inherits
                    // span:count: read the range as both arguments.
                    if colons > 0, let kept = objcIndex.positionalArgumentPrefix(selector) {
                        // `values` is x0-x7, so no stack argument is kept:
                        // its offset depends on the sizes before it.
                        let explicit = (0 ..< colons).map { argument in
                            argument < kept && 2 + argument < values.count ? values[2 + argument] : AbstractValue.unknown
                        }
                        argumentsByAddress[address] = ([receiver, selectorValue] + explicit).map(sanitizeValue)
                        strategy = "objc-maybe-nonpositional"
                        continue
                    }
                    // With no signature the explicit arguments are laid out
                    // as all integers, x2 on. A floating-point argument
                    // travels in v0 and on, so a value left in one of them
                    // for the send disproves that layout: `put:1.5 at:7`
                    // rendered `put:7 at:?`.
                    let integerGap = (0 ..< min(colons, 6)).contains { argument in
                        let index = 2 + argument
                        guard index < values.count else { return true }
                        let value = sanitizeValue(values[index])
                        return value == .unknown || value == .argument(index)
                    }
                    if colons > 0, setsFloatingPointArgument(before: address, integerGap: integerGap, receiver: receiver) {
                        argumentsByAddress[address] = ([receiver, selectorValue]
                            + Array(repeating: AbstractValue.unknown, count: colons)).map(sanitizeValue)
                        strategy = "objc-untyped-float"
                        continue
                    }
                }
            }
            // Stack values follow the register arguments by position, so the
            // registers are padded to their full count first: appended after a
            // trimmed list they slid into the fixed positions, and
            // `[NSArray arrayWithObjects:a, b, nil]` rendered its nil sentinel as
            // the first object (`arrayWithObjects:0`).
            if let callee = calleeByAddress[address],
               let selector = selectorName(callee: callee, arguments: values) {
                let colons = selector.filter { $0 == ":" }.count
                if isVariadicObjCSelector(selector) {
                    let fixed = min(2 + colons, 8)
                    var laidOut = (0 ..< fixed).map { $0 < values.count ? values[$0] : .unknown }
                    if selector.hasSuffix("WithObjects:") || selector.hasSuffix("WithObjectsAndKeys:") {
                        // nil-terminated: the list ends at the first nil, and an
                        // empty list ends at the fixed one.
                        if laidOut.last != .immediate(0) {
                            if let end = site.stackArguments.firstIndex(of: .immediate(0)) {
                                laidOut += site.stackArguments[...end]
                            } else {
                                unprovenVariadicSites.insert(address)
                            }
                        }
                    } else {
                        // A format whose conversions are not readable: the count
                        // is unknown, and contiguous stack slots may be spills.
                        unprovenVariadicSites.insert(address)
                    }
                    argumentsByAddress[address] = laidOut.map(sanitizeValue)
                    strategy = "objc-variadic"
                    continue
                }
                // With no signature the arguments' sizes are unknown. One
                // eight-byte slot per argument holds only where the area has
                // exactly one aligned store per argument: packed arguments
                // (two ints in one slot, or one at sp+4) leave fewer, and an
                // argument wider than a slot leaves more.
                let fixedStackCount = max(0, colons - 6)
                if fixedStackCount > 0, site.stackArgumentWidths.count == fixedStackCount {
                    values = (0 ..< 8).map { $0 < values.count ? values[$0] : .unknown }
                        + site.stackArguments.prefix(fixedStackCount)
                }
            }
            // An ordinary setter's assigned value is one source formal,
            // even when neither its value nor receiver placement is proved.
            // Keep it unplaced instead of reading a guessed positional word;
            // the separate selfValueBySite receiver remains unchanged.
            if unplacedSetterValueSites.contains(address) {
                argumentsByAddress[address] = [.unknown]
                strategy = "unplaced-setter-value"
                continue
            }
            // A generic specialization whose concrete parameter layout is
            // unavailable has no proved mapping from machine inputs to source
            // formals. Keep that uncertainty explicit, including without a
            // body summary; neither a highest register nor printed A is arity.
            if unprovenGenericLayoutSites.contains(address) {
                argumentsByAddress[address] = []
                unprovenVariadicSites.insert(address)
                strategy = "unproven-generic-layout"
                continue
            }
            // An in-image callee no signature describes passes what its body
            // reads: `bump(void)` after `printf` rendered `bump(printf(…))`,
            // and an outlined fragment that reads no argument register took
            // whatever x0 held.
            // A Swift signature names its parameters even where the -O body
            // ignores them (`gen<A>(arg0, arg1)`), so only a callee with none
            // (C, `sub_…`, an outlined fragment) is bounded by its body. A
            // specialization that drops or reshapes parameters prints its
            // original's signature, not its own, so it has none either:
            // `<Arg[0] = Dead> of helperI(Swift.Int, Swift.Int)` takes x0
            // alone, and positionally read `helperI(arg1, arg1)`.
            // A closure's printed signature lists its formals only; what it
            // captured follows them as more arguments (`ldr x1, [x20, #0x10];
            // b closure #1` passed k after y, and rendered `closure #1 (arg0)`).
            // A named local function and a `defer` body (`$defer #1 ()`)
            // are lowered the same way.
            if let target = callTargets[address], let summary = registerSummaries[target],
               calleeByAddress[address].flatMap({ DisassembledFunction.splitSignature($0) }) == nil
                || calleeByAddress[address].map({ !followsASignature(target: target, callee: $0) }) == true
                || calleeByAddress[address].map(DisassembledFunction.isLocalFunctionName) == true,
               calleeByAddress[address].flatMap({ selectorName(callee: $0, arguments: values) }) == nil,
               calleeByAddress[address].flatMap(DisassembledFunction.knownCArity(of:)) == nil || isNameTwin(address) {
                // A register below the highest one read that the body never
                // reads holds whatever the caller left there, not an argument:
                // `useSecond` writes x0 before reading it, and
                // `useSecond(5, 7)` showed the stale 5. Every register
                // through the highest the body's instructions prove (directly
                // or through an exact branch alias) is a parameter, so an
                // unknown one is `?`, not absent:
                // `sink(long)` called with nothing tracked rendered `sink()`.
                // A possible read through an opaque call proves no additional
                // source argument, even when its caller left a known word.
                // Keep that uncertainty as an unknown tail, not a count that
                // changes with the caller's live registers.
                let proven = summary.provenArgumentCount
                let unprovenIntegerTail = summary.argumentCount > proven
                let unprovenFloatingTail = UInt16(summary.mayReadFloatArguments) >> summary.provenFloatArgumentCount != 0
                var bounded = (0 ..< proven).map {
                    $0 < values.count && summary.provenArgumentReads.contains($0)
                        ? sanitizeValue(values[$0]) : AbstractValue.unknown
                }
                // A body that reads v registers has floating-point parameters
                // on their own counter. Alone, they are its arguments in
                // order. Beside integer ones, the order between the two banks
                // is not in the body, so each parameter is `?`: `mixed(long,
                // double, long)` rendered `mixed(?, 7)`, the 7 in the Double's
                // place, and `takef3(double, double, double)` `takef3()`.
                let floats = summary.provenFloatArgumentCount
                if unprovenFloatingTail {
                    // Unknown FP formals may precede these GP words in source.
                    // Do not assign a known value to an unproved mixed position.
                    let fixedPrefix = resolver.compilerHelperGPInputPrefixes[target] ?? 0
                    bounded = bounded.enumerated().map { $0.offset < fixedPrefix ? $0.element : .unknown }
                }
                if floats > 0 {
                    // A constant renders as a float of the width the body
                    // reads it at, not as its bit pattern.
                    func floatArgument(_ index: Int) -> AbstractValue {
                        guard index < site.floatArguments.count else { return .unknown }
                        let value = sanitizeValue(site.floatArguments[index])
                        if let bits = summary.floatArgumentWidths[index] {
                            return ValueTracer.floatOperand(value, bits: bits)
                        }
                        return value
                    }
                    bounded = bounded.isEmpty && !unprovenIntegerTail && !unprovenFloatingTail
                        ? (0 ..< floats).map(floatArgument)
                        : Array(repeating: .unknown, count: bounded.count + floats)
                }
                argumentsByAddress[address] = bounded
                // A body that loads from the caller's outgoing area takes
                // stack arguments too: `c9(?)` claimed one argument where
                // the call also passes 100 at [sp]. Their count is not
                // proven, so the list ends in `…`. Possible GP inputs past
                // the proved prefix have the same unresolved source arity.
                if summary.readsIncomingStack || unprovenIntegerTail || unprovenFloatingTail {
                    unprovenVariadicSites.insert(address)
                }
                strategy = "body-reads"
                continue
            }
            // An async callee not laid out above takes its formals behind an
            // indirect result's buffer in x0, and x0 may hold the callee
            // context: by position `bigRes(_ x: Int) async -> Big5` read
            // `bigRes(?, arg0)` and `bumpG()` read `bumpG(?)`. Its declared
            // parameters are shown, each unknown.
            // A resume funclet's name prints its function's signature, but it
            // takes only the context.
            // So does a generic function whose tuple result takes its buffers
            // first, from x0: `split<A>(_: A, _: Int) -> (A, Swift.Int)` read
            // `split<A>(local_18, local_20, ?, 0x4010)`, the buffer as `x` and
            // the metadata as an argument.
            if let callee = calleeByAddress[address], !callee.contains("resume partial function for "),
               let signature = DisassembledFunction.splitSignature(callee),
               signature.isAsync || Self.returnsGenericTupleFromX0(callee),
               let range = DisassembledFunction.outermostArgumentListRange(of: signature.head) {
                let parameters = DisassembledFunction.splitTopLevelArguments(signature.head[range])
                    .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                argumentsByAddress[address] = parameters.map { _ in .unknown }
                strategy = "declared-count"
                continue
            }
            // A bare C symbol outside this image that no table, declaration
            // or body bounds: its arity is not in the binary. The registers
            // the call found are not its arguments: `extern void A(void)`
            // called after `P(a)` read `A(r0)`, P's stale result, and `P(a +
            // 1)` with x0 untracked read `P()`. It renders `A(…)`.
            if undeclaredCImportCalls.contains(address) {
                argumentsByAddress[address] = []
                unprovenVariadicSites.insert(address)
                strategy = "unproven-arity"
                continue
            }
            // A member an extension adds, called with its `self` in x20,
            // takes its formals from x0 and nothing of `self` after them:
            // a later register is the hidden Self metadata or witness
            // table, or whatever the caller left. `(extension in
            // GenExLib):GenExLib.Shape4.ext(Swift.Int) -> Swift.Int` on an
            // opened existential read `ext(self: …, arg1, ?, ?, <the
            // projected address>)`, x3 the temporary that address passed
            // through. With every formal one general or one floating-point
            // register, it shows exactly those. So does a protocol witness
            // thunk, which has its requirement's convention: `protocol
            // witness for sample.Shape.describe(self: …, 0x1000081f8,
            // 0x1000080c0)` showed Self's metadata and the witness table.
            // A specialization's name prints formals its body may no
            // longer take, and is left as found.
            if selfValueBySite[address] != nil, let callee = calleeByAddress[address],
               Self.takesOnlyFormalsBesideContextSelf(callee),
               let signature = DisassembledFunction.splitSignature(callee),
               let range = DisassembledFunction.outermostArgumentListRange(of: signature.head),
               case let parameters = DisassembledFunction.splitTopLevelArguments(signature.head[range])
                   .filter({ !$0.trimmingCharacters(in: .whitespaces).isEmpty }),
               case let classes = parameters.map({
                   Self.scalarParameterClass($0, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex)
               }),
               classes.allSatisfy({ $0 == .integer || $0 == .floating }) {
                // Each formal from its own bank, in order: a Double is in
                // d0 whatever x0 holds.
                var general = 0, floating = 0
                argumentsByAddress[address] = classes.map { kind in
                    if kind == .integer {
                        defer { general += 1 }
                        return general < values.count ? sanitizeValue(values[general]) : .unknown
                    }
                    defer { floating += 1 }
                    return floating < site.floatArguments.count ? sanitizeValue(site.floatArguments[floating]) : .unknown
                }
                strategy = "extension-formals"
                continue
            }
            // A value type's member an extension adds, with no `self` in
            // x20, takes its formals from x0 and then at most `self`'s
            // words: a register past those is the caller's.
            // `(extension in M):Swift.Int.emPlus(Swift.Int) -> Swift.Int`
            // read `emPlus(arg2, arg0, arg2)`, the formal, `self`, and the
            // formal's source still in x2. Whether the member is mutating,
            // and so takes `self` by address instead, its name does not
            // say; either way nothing past those registers is its argument.
            if selfValueBySite[address] == nil, let callee = calleeByAddress[address],
               callee.hasPrefix("(extension in "), let close = callee.range(of: "):"),
               let signature = DisassembledFunction.splitSignature(callee),
               let range = DisassembledFunction.outermostArgumentListRange(of: signature.head),
               case let member = signature.head[close.upperBound..<range.lowerBound].dropLast(),
               let dot = member.lastIndex(of: "."),
               let words = Self.extensionReceiverWords(String(member[..<dot])),
               case let parameters = DisassembledFunction.splitTopLevelArguments(signature.head[range])
                   .filter({ !$0.trimmingCharacters(in: .whitespaces).isEmpty }),
               parameters.allSatisfy({
                   Self.scalarParameterClass($0, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) == .integer
               }),
               values.count > parameters.count + words {
                argumentsByAddress[address] = values.prefix(parameters.count + words).map(sanitizeValue)
                strategy = "extension-value-bound"
                continue
            }
            // A type metadata accessor of another image takes the request
            // in x0 and, only when its type is generic, the arguments'
            // metadata after it. The import's name does not say which, and
            // there is no body to read: `type metadata accessor for
            // GenExLib.Klass(0, arg1, arg2)` named the caller's own formals,
            // still in x1 and x2, for a class that is not generic. Where a
            // later register holds a value, it shows its request and an
            // unknown tail. Only such an accessor gets this far: one in the
            // image was laid out from its body, and a system library's from
            // the SDK table's count.
            if let callee = calleeByAddress[address], callee.hasPrefix("type metadata accessor for "),
               let shown = sanitize(values), shown.dropFirst().contains(where: { $0 != .unknown }) {
                argumentsByAddress[address] = [shown[0]]
                unprovenVariadicSites.insert(address)
                strategy = "metadata-accessor-request"
                continue
            }
            if let values = sanitize(values) {
                argumentsByAddress[address] = values
            } else if unavailableBodyInputSites.contains(address), strategy == "positional",
                      calleeByAddress[address] != nil {
                // Only an unplaced positional layout needs this decline.
                // A handled metadata contract (such as x21 for willThrow)
                // keeps its ABI even when every tracked value is unknown.
                argumentsByAddress[address] = []
                unprovenVariadicSites.insert(address)
                strategy = "unproven-arity"
            }
        }

        // In a function with no signature (a C symbol, a stripped body) an
        // `argN` is the whole register the body read on entry, not a typed
        // formal with undefined bits above its width: every bit of it is
        // that word's. Passed on to an `int` parameter its low 32 bits are
        // proven, where `lj(v) { longjmp(jb, v); }` rendered `longjmp(…,
        // ?)` over a plain `mov x1, x0`.
        let registerWordArgumentTypes = Self.registerWordArgumentTypes(
            argumentTypes, isObjCMethod: function.objcMethod != nil,
            signatureKnown: DisassembledFunction.signatureKnown(
                displayName: function.analysisDisplayName, objcSignature: nil))
        // Apply a scalar argument's physical view before collecting producer
        // uses, as well as before rendering. A wider, unproved read becomes
        // unknown; its producer must still execute as a standalone call.
        for (address, types) in laidOutTypes {
            guard let values = argumentsByAddress[address], values.count == types.count else { continue }
            argumentsByAddress[address] = zip(values, types).map { rawValue, type in
                let value: AbstractValue
                if cIntegerArgumentSites.contains(address) {
                    value = Self.cIntegerArgumentValue(rawValue, type: type, arguments: registerWordArgumentTypes,
                        atomType: integerScalarAtomType)
                } else if swiftIntegerArgumentSites.contains(address) {
                    value = Self.integerScalarValue(rawValue, type: type,
                        arguments: argumentTypes, atomType: integerScalarAtomType)
                } else {
                    value = rawValue
                }
                // Literal spelling is already supplied by the typed renderer;
                // an immediate has no producer to consume here.
                if case .immediate = value { return value }
                return Self.floatingPointValue(value, type: type)
            }
        }

        /// Runtime entry points with a fixed public ABI often inherit unrelated
        /// live values in later argument registers. Keep only parameters the
        /// helper actually accepts before embedding it in a source expression.
        func normalizedArguments(callee: String, values: [AbstractValue], at address: UInt64?) -> [AbstractValue] {
            // Not for a call to an in-image function that shares the name.
            if let address, isNameTwin(address) { return values }
            return DisassembledFunction.knownCArity(of: callee, namedABIContract: address.map(namedABISites.contains) ?? false)
                .map { Array(values.prefix($0)) } ?? values
        }

        /// Render a runtime helper as the source send it lowers from.
        /// The table lives with `MessageSend` in Pseudo.swift — one definition,
        /// used by both the nested-expression and statement paths.
        func objcRuntimeIdiom(callee: String, arguments: [AbstractValue], depth: Int) -> String? {
            guard depth < 8 else { return nil }
            let rendered = arguments.prefix(2).map { renderValue($0, depth: depth + 1) }
            return DisassembledFunction.objcRuntimeIdiom(callee: callee, arguments: Array(rendered))
        }

        /// Reconstruct an array literal from the values stored into its allocation.
        /// Only a homogeneous literal — exactly `count` element stores, no boxed
        /// `[Any]` type-metadata interleaved — is rendered `[e0, …]`; anything else
        /// (a boxed existential array, an unrecovered element) stays `[…]`, so the
        /// contents are never fabricated.
        func renderArrayLiteral(site: UInt64, count: Int, depth: Int) -> String {
            let stored = analysis.arrayElements[site] ?? [:]
            guard count > 0, stored.count == count, depth < 5 else { return "[…]" }
            var elements: [String] = []
            for (_, value) in stored.sorted(by: { $0.key < $1.key }) {
                let rendered = renderValue(sanitizeValue(value), depth: depth + 1)
                guard rendered != "?", !DisassembledFunction.isGenericPlumbingArgument(rendered)
                else { return "[…]" }
                elements.append(rendered)
            }
            return "[\(elements.joined(separator: ", "))]"
        }

        /// The enum-case name for a compared operand, when it is a bare tag
        /// immediate of a known no-payload enum — `enumType` from a
        /// `__derived_enum_equals` callee, else inferred from a seeded enum
        /// argument on the other side. Nil declines to the operand's raw form.
        func enumCaseOperand(_ value: AbstractValue, enumType: String?) -> String? {
            guard let enumType, case .immediate(let tag) = sanitizeValue(value),
                  tag <= UInt64(Int.max),
                  let name = enumCaseIndex.caseName(ofEnum: enumType, tag: Int(tag))
            else { return nil }
            return "\(enumType).\(name)"
        }

        /// The enum type of a comparison operand that is a seeded no-payload enum
        /// argument, unwrapping the optimizer's `& 0xFF` tag-extraction mask.
        func enumArgumentType(of value: AbstractValue) -> String? {
            switch value {
            case .argument(let index):
                return argumentEnumTypes[index]
            case .selfFieldValue(offset: 0) where selfEnumType != nil:
                return selfEnumType
            case .binary(.bitAnd, let inner, .immediate(let mask))
                where mask == 0xFF || mask == 0xFFFF || mask == 0xFFFF_FFFF:
                return enumArgumentType(of: inner)
            default:
                return nil
            }
        }

        /// The operand render for a comparison side: the enum case name when it is
        /// a literal tag, the raw expression (mask stripped for a seeded enum arg)
        /// otherwise.
        func comparisonOperand(_ value: AbstractValue, enumType: String?, depth: Int) -> String {
            if let cased = enumCaseOperand(value, enumType: enumType) { return cased }
            // A seeded enum arg wrapped in `& 0xFF` is just the arg — the mask is
            // the tag extraction, redundant once we know it is an enum.
            if enumArgumentType(of: value) != nil,
               case .binary(.bitAnd, let inner, _) = value {
                return renderValue(inner, depth: depth + 1)
            }
            return renderValue(value, depth: depth + 1)
        }

        /// The inverse comparison operator, or nil when `op` isn't a comparison —
        /// which doubles as the "is this a comparison?" gate (so an arithmetic
        /// `enumArg + 1` never routes through the enum-naming path).
        func invertedComparison(_ op: AbstractBinaryOperator) -> AbstractBinaryOperator? {
            switch op {
            case .equal: return .notEqual
            case .notEqual: return .equal
            case .less: return .greaterEqual
            case .lessEqual: return .greater
            case .greater: return .lessEqual
            case .greaterEqual: return .less
            case .unsignedLess: return .unsignedGreaterEqual
            case .unsignedLessEqual: return .unsignedGreater
            case .unsignedGreater: return .unsignedLessEqual
            case .unsignedGreaterEqual: return .unsignedLess
            default: return nil
            }
        }

        /// The mirrored comparison — `a op b` ⇔ `b mirror(op) a` — for putting a
        /// constant operand on the right (`1 == arg0` → `arg0 == 1`, `0 < arg0` →
        /// `arg0 > 0`), which reads like the Swift source rather than the lowered
        /// `subs`/`cbz` form. Nil for a non-comparison (never reordered).
        func mirroredComparison(_ op: AbstractBinaryOperator) -> AbstractBinaryOperator? {
            switch op {
            case .equal: return .equal
            case .notEqual: return .notEqual
            case .less: return .greater
            case .lessEqual: return .greaterEqual
            case .greater: return .less
            case .greaterEqual: return .lessEqual
            case .unsignedLess: return .unsignedGreater
            case .unsignedLessEqual: return .unsignedGreaterEqual
            case .unsignedGreater: return .unsignedLess
            case .unsignedGreaterEqual: return .unsignedLessEqual
            default: return nil
            }
        }

        /// Whether a value is provably a boolean (0/1) expression: a comparison,
        /// a `Bool` parameter, a synthesized `==`, the `& 1`/`^ 1` normalization
        /// of one, a `0`/`1` literal, or a select both of whose arms are boolean.
        /// This is the gate for reconstructing `&&`/`||` — folding requires the
        /// non-literal arm to be a proven boolean, so a genuine integer ternary
        /// carrying a `0`/`1` is never mislabelled a logical operator.
        func isBooleanValued(_ value: AbstractValue) -> Bool {
            switch value {
            case .binary(let op, let lhs, let rhs):
                if invertedComparison(op) != nil { return true }
                if op == .bitAnd, case .immediate(let mask) = rhs, mask & 1 == 1 {
                    return isBooleanValued(lhs)
                }
                if op == .bitXor, case .immediate(1) = rhs {
                    return isBooleanValued(lhs)
                }
                return false
            case .argument(let index):
                return boolArguments.contains(index)
            case .selfFieldValue(let offset):
                let type = fieldInfo(at: offset, bytes: 1)?.type
                return type == "B" || type == "Swift.Bool"
            case .immediate(let k):
                return k == 0 || k == 1
            case .callResult(let addr):
                guard !nonScalarObjCResultSites.contains(addr) else { return false }
                return calleeByAddress[addr].map {
                    $0.contains("__derived_enum_equals") || $0.contains("__derived_struct_equals")
                } ?? false
            case .select(_, let whenTrue, let whenFalse):
                return isBooleanValued(whenTrue) && isBooleanValued(whenFalse)
            default:
                return false
            }
        }

        /// Render a value known to be boolean, negated if asked — preferring
        /// `renderBoolean` (which inverts a comparison cleanly), else the plain
        /// render with a `!(…)` wrap for a needed negation. Nil if not boolean.
        func renderBooleanOperand(_ value: AbstractValue, negated: Bool, depth: Int) -> String? {
            guard isBooleanValued(value) else { return nil }
            if let b = renderBoolean(value, negated: negated, depth: depth) { return b }
            let plain = renderValue(value, depth: depth)
            return negated ? "!(\(plain))" : plain
        }

        /// A boolean-valued select is a short-circuit `&&`/`||`: `C ? T : F` where
        /// one arm is a `false`/`true` literal and the other is a proven boolean.
        /// `C?1:F`=`C||F`, `C?0:F`=`!C&&F`, `C?T:1`=`!C||T`, `C?T:0`=`C&&T`. Nil
        /// (declining to the raw ternary) when the shape isn't one: a genuine
        /// integer ternary, or both arms literal (bool-vs-int ambiguous).
        func renderLogicalSelect(
            _ condition: AbstractValue, _ whenTrue: AbstractValue, _ whenFalse: AbstractValue,
            negated: Bool, depth: Int
        ) -> String? {
            // `(cond ? 1 : 0)` materializes the boolean `cond`; `(cond ? 0 : 1)`
            // materializes `!cond`. A value identity (same 0/1) — safe regardless
            // of the result type — but only when `cond` is a proven boolean, so a
            // genuine integer ternary with 0/1 arms is left alone.
            if case .immediate(let t) = whenTrue, case .immediate(let f) = whenFalse,
               t <= 1, f <= 1, t != f, isBooleanValued(condition) {
                // t==1 ⇒ cond ; t==0 ⇒ !cond ; then compose the outer negation.
                return renderBooleanOperand(condition, negated: (t == 0) != negated, depth: depth + 1)
            }
            var condNegated: Bool
            var isOr: Bool
            let other: AbstractValue
            if case .immediate(1) = whenTrue { condNegated = false; isOr = true; other = whenFalse }
            else if case .immediate(0) = whenTrue { condNegated = true; isOr = false; other = whenFalse }
            else if case .immediate(1) = whenFalse { condNegated = true; isOr = true; other = whenTrue }
            else if case .immediate(0) = whenFalse { condNegated = false; isOr = false; other = whenTrue }
            else { return nil }
            // The other arm must be a real (non-literal) proven boolean — the
            // proof that this select is boolean-valued, not an integer ternary.
            if case .immediate = other { return nil }
            guard isBooleanValued(other) else { return nil }
            // An outer negation distributes by De Morgan: !(a && b) = !a || !b.
            var otherNegated = false
            if negated { condNegated.toggle(); otherNegated = true; isOr.toggle() }
            guard let c = renderBooleanOperand(condition, negated: condNegated, depth: depth + 1),
                  let o = renderBooleanOperand(other, negated: otherNegated, depth: depth + 1)
            else { return nil }
            return "(\(c) \(isOr ? "||" : "&&") \(o))"
        }

        /// The exposed-unsigned operator notation for a comparison we cannot prove
        /// a signed Swift meaning for — a distinct marker so the reader sees it is
        /// an unsigned machine comparison, never a fabricated signed `<`.
        func unsignedSymbol(_ op: AbstractBinaryOperator) -> String {
            switch op {
            case .unsignedLess: return "<\u{1D41}"          // <ᵁ
            case .unsignedLessEqual: return "<=\u{1D41}"
            case .unsignedGreater: return ">\u{1D41}"
            case .unsignedGreaterEqual: return ">=\u{1D41}"
            default: return op.symbol
            }
        }

        /// Render an unsigned machine comparison (ARM64 cc LO/HS/HI/LS) per the
        /// operand's recovered type — the U1 fix. Three outcomes, never a bare
        /// signed comparison:
        ///  · proven `UInt` operand → a plain `<` (correct for unsigned);
        ///  · proven signed operand compared `<`/`<=` against a non-negative
        ///    constant `N` → the proven range idiom `(0 <= x) && (x < N)`
        ///    (`x <ᵤ N ⇔ 0<=x && x<N` for `N < 2^63`);
        ///  · otherwise → the exposed unsigned operation `x <ᵁ y`.
        func renderUnsignedComparison(
            _ op: AbstractBinaryOperator, _ lhs: AbstractValue, _ rhs: AbstractValue,
            negated: Bool, depth: Int
        ) -> String {
            let effectiveOp = negated ? invertedComparison(op)! : op
            // Normalize to (variable side, constant?) with the variable on the left.
            let varSide: AbstractValue, other: AbstractValue, viewOp: AbstractBinaryOperator
            var constant: UInt64?
            if case .immediate(let n) = rhs {
                varSide = lhs; other = rhs; viewOp = effectiveOp; constant = n
            } else if case .immediate(let n) = lhs, let mirror = mirroredComparison(effectiveOp) {
                varSide = rhs; other = lhs; viewOp = mirror; constant = n
            } else {
                varSide = lhs; other = rhs; viewOp = effectiveOp
            }
            let varType = TypeInference.typeOf(varSide, arguments: argumentTypes)
            let x = comparisonOperand(varSide, enumType: nil, depth: depth)

            // Proven unsigned (UInt): the unsigned compare IS a plain Swift `<`,
            // unless the other side is a signed value: Swift compares a UInt
            // with an Int mathematically (`0 < -1` is false), the machine by
            // bit pattern (true).
            let otherIsSigned = constant == nil
                && TypeInference.typeOf(other, arguments: argumentTypes).isSignedInteger
            if varType.isUnsignedInteger, !otherIsSigned {
                return "(\(x) \(viewOp.signedForm.symbol) "
                    + "\(comparisonOperand(other, enumType: nil, depth: depth)))"
            }
            // Proven signed + non-negative constant + `<`/`<=`: the range idiom.
            if varType.isSignedInteger, let n = constant, n <= UInt64(Int64.max),
               viewOp == .unsignedLess || viewOp == .unsignedLessEqual {
                let cmp = viewOp == .unsignedLess ? "<" : "<="
                return "((0 <= \(x)) && (\(x) \(cmp) \(Self.renderImmediate(n))))"
            }
            // Signedness unknown / unprovable shape: expose the unsigned operation.
            return "(\(x) \(unsignedSymbol(viewOp)) "
                + "\(comparisonOperand(other, enumType: nil, depth: depth)))"
        }

        /// Recognizes enum equality (`c == .case` / `!= .case`) and the boolean
        /// noise around it — the redundant `& 1` normalization mask and the
        /// `^ 1` logical-NOT the compiler emits for `!=`. Returns nil (declining
        /// to the raw form) for anything that isn't a boolean expression it can
        /// improve, so ordinary comparisons render through the normal path.
        func renderBoolean(_ value: AbstractValue, negated: Bool, depth: Int) -> String? {
            switch value {
            case .select(let condition, let whenTrue, let whenFalse):
                // A short-circuit `&&`/`||`.
                return renderLogicalSelect(condition, whenTrue, whenFalse, negated: negated, depth: depth)
            case .argument(let index) where boolArguments.contains(index):
                // A Bool parameter is a boolean value (0/1); `!b` and truthiness
                // tests fold against it, and its raw form is just `arg`.
                return negated ? "!arg\(index)" : "arg\(index)"
            case .selfFieldValue(let offset) where objcFieldSyntax:
                // A whole Objective-C _Bool is 0/1. Require a decoded
                // one-byte read and no conflicting access or alias width.
                guard selfFieldReadWidths[offset] == Set([1]), let fieldMap,
                      case .success(.whole(let name, "B")) = fieldMap.lookup(offset: offset, bytes: 1),
                      analysis.selfFieldAccesses.values.contains(where: {
                          $0.offset == offset && $0.bytes == 1 && $0.registerBytes == nil
                              && !$0.isWrite && !$0.isAddressOf
                      })
                else { return nil }
                let path = fieldPath(name)
                return negated ? "!\(path)" : path
            case .binary(.bitAnd, let lhs, .immediate(let mask))
                where mask & 1 == 1 && isBooleanValued(lhs):
                // Word normalization is redundant only for a proven 0/1 value.
                return renderBoolean(lhs, negated: negated, depth: depth)
            case .binary(.bitXor, let lhs, .immediate(1)):
                // `x ^ 1` is logical NOT of a boolean x.
                return renderBoolean(lhs, negated: !negated, depth: depth)
            case .binary(let op, let lhs, let rhs):
                // Only comparisons are boolean; `invertedComparison` returning
                // non-nil is the gate (so `enumArg + 1` never names `1` a case).
                guard invertedComparison(op) != nil else { return nil }
                // An unsigned machine comparison never renders as a bare signed
                // `<` — its Swift meaning depends on the operand's recovered type.
                if op.isUnsignedComparison {
                    return renderUnsignedComparison(op, lhs, rhs, negated: negated, depth: depth)
                }
                // A signed machine ordering (`lt`, `gt`, ...) on an operand
                // typed unsigned: a plain `<` there reads as unsigned, so
                // `Int(bitPattern: a) > Int(bitPattern: b) ? a : b` read
                // exactly as `max(a, b)`. The signed operation is exposed.
                if [.less, .lessEqual, .greater, .greaterEqual].contains(op),
                   [lhs, rhs].contains(where: { TypeInference.typeOf($0, arguments: argumentTypes).isUnsignedInteger }) {
                    var effectiveOp = negated ? invertedComparison(op)! : op
                    var (l, r) = (lhs, rhs)
                    let rhsIsConstant = if case .immediate = rhs { true } else { false }
                    if case .immediate = lhs, !rhsIsConstant, let mirror = mirroredComparison(effectiveOp) {
                        (l, r) = (rhs, lhs); effectiveOp = mirror
                    }
                    return "(\(comparisonOperand(l, enumType: nil, depth: depth)) \(effectiveOp.symbol)\u{02E2} "
                        + "\(comparisonOperand(r, enumType: nil, depth: depth)))"
                }
                // A single-register (reference) optional compared to 0 is a nil
                // check: `r != 0` reads `r != nil`. Only when the operand's
                // recovered type is `.optional`, so an integer `!= 0` is untouched.
                if op == .equal || op == .notEqual {
                    for (opt, zero) in [(lhs, rhs), (rhs, lhs)] {
                        guard case .immediate(0) = zero,
                              TypeInference.typeOf(opt, arguments: argumentTypes).category == .optional
                        else { continue }
                        let effectiveOp = negated ? invertedComparison(op)! : op
                        return "(\(renderValue(opt, depth: depth + 1)) \(effectiveOp.symbol) nil)"
                    }
                }
                // Boolean falsity/truth test: `(bool == 0)` = !bool, `(bool != 0)`
                // = bool, `(bool == 1)` = bool, `(bool != 1)` = !bool — but only
                // when the other operand is itself a recognized boolean, so a
                // genuine zero-test on an integer (`(arg0 & 1) == 0`) is left
                // alone. This peels the double-negation the compiler emits for
                // `if x == .case { … }` (lowered as `(x == .case) == 0 ? … : …`).
                if op == .equal || op == .notEqual {
                    for (boolSide, litSide) in [(lhs, rhs), (rhs, lhs)] {
                        guard case .immediate(let lit) = litSide, lit == 0 || lit == 1
                        else { continue }
                        let negateFold = (op == .equal) == (lit == 0)
                        if let folded = renderBoolean(
                            boolSide, negated: negated != negateFold, depth: depth
                        ) { return folded }
                    }
                }
                let effectiveOp = negated ? invertedComparison(op)! : op
                // Only intervene when there's something to improve: an enum to
                // name (the immediate side is cased using the arg side's type),
                // or a pending negation. Same type to both — only the immediate
                // operand names; the arg operand isn't an immediate so it renders.
                let enumType = enumArgumentType(of: lhs) ?? enumArgumentType(of: rhs)
                guard enumType != nil || negated else { return nil }
                // For a non-enum comparison, put a lone constant operand on the
                // right (source order) just as the plain-render path does; an
                // enum comparison instead positions the tag via the case naming.
                if enumType == nil, case .immediate = lhs, case .immediate = rhs {
                    // const vs const — no reordering
                } else if enumType == nil, case .immediate = lhs,
                          let mirror = mirroredComparison(effectiveOp) {
                    return "(\(comparisonOperand(rhs, enumType: nil, depth: depth))"
                        + " \(mirror.symbol) \(comparisonOperand(lhs, enumType: nil, depth: depth)))"
                }
                let l = comparisonOperand(lhs, enumType: enumType, depth: depth)
                let r = comparisonOperand(rhs, enumType: enumType, depth: depth)
                return "(\(l) \(effectiveOp.symbol) \(r))"
            case .callResult(let addr):
                // `Enum.__derived_enum_equals(a, b)` is the synthesized `==`.
                guard !nonScalarObjCResultSites.contains(addr), !twoWordObjCResultSites.contains(addr), let callee = calleeByAddress[addr],
                      callee.contains("__derived_enum_equals"),
                      let args = argumentsByAddress[addr], args.count == 2
                else { return nil }
                let enumType = Self.derivedEnumEqualsType(callee)
                let op = negated ? "!=" : "=="
                let l = comparisonOperand(args[0], enumType: enumType, depth: depth)
                let r = comparisonOperand(args[1], enumType: enumType, depth: depth)
                return "(\(l) \(op) \(r))"
            default:
                return nil
            }
        }

        /// The float width (16, 32 or 64) an expression is anchored to — the signal
        /// that a bare `.immediate` beside it is an IEEE bit pattern, not an
        /// integer. Only a float ARGUMENT, a conversion to float, or a call whose
        /// callee's signature returns a float anchors it: a bare immediate is
        /// exactly the ambiguous case being resolved, so it is never a base
        /// case, and an integer body never matches. A conversion to integer, a
        /// float's bits read as an integer (`fmov x8, d0`), or a bit-level
        /// operator ends the float context below it.
        func floatWidth(_ value: AbstractValue) -> Int? {
            switch value {
            case .argument(let index):
                // The legacy floatInfo groups half with single precision.
                if argumentTypes[index] == .floating(16) { return 16 }
                guard let floatInfo, floatInfo.indices.contains(index) else { return nil }
                return floatInfo.isDouble ? 64 : 32
            case .callResult(let site):
                // -Onone calls `Double.init(_:)` where -O emits `scvtf`.
                switch calleeByAddress[site].flatMap(Self.swiftReturnTypeName(ofDemangled:)) {
                case "Swift.Double"?, "Swift.Float64"?, "Swift.CGFloat"?, "CoreGraphics.CGFloat"?: return 64
                case "Swift.Float"?, "Swift.Float32"?: return 32
                case "Swift.Float16"?: return 16
                default: return nil
                }
            case .binary(.bitAnd, _, _), .binary(.bitOr, _, _), .binary(.bitXor, _, _),
                 .binary(.shiftLeft, _, _), .binary(.shiftRight, _, _), .binary(.arithmeticShiftRight, _, _):
                // A bit-level operator's result is an integer, whatever it read:
                // `str d0, [sp]; ldrb w8, [sp]; cmp x8, #7` is `(arg0 & 255)`,
                // and through it the 7 rendered `3.5e-323`.
                return nil
            case .binary(_, let lhs, let rhs):
                return floatWidth(lhs) ?? floatWidth(rhs)
            case .unary(.bitwiseNot, _), .unary(.byteSwap, _), .unary(.leadingZeros, _),
                 .unary(.leadingSignBits, _), .unary(.bitReverse, _):
                return nil
            case .unary(.toFloat(let bits), _), .unary(.unsignedToFloat(let bits), _),
                 .unary(.floatConstant(let bits), _):
                return bits
            case .unary(.floatResult(let bits, _), _): return bits
            case .unary(.toInteger, _), .unary(.bitPattern, _):
                return nil
            case .unary(_, let operand):
                return floatWidth(operand)
            default:
                return nil
            }
        }

        // What x20 is called where no field names it: a forwarder's is its
        // closure context, not a `self`.
        let receiverName = Self.isPartialApplyForwarder(function) ? "context" : "self"
        func renderValue(_ rawValue: AbstractValue, depth: Int) -> String {
            // Precision is consumed by physical projections, not printed.
            // Peel it without another renderer frame: a chain of FP calls
            // otherwise exhausts a small worker stack before its depth bound.
            var value = rawValue
            while case .unary(.floatResult, let operand) = value { value = operand }
            if case .callResult(let site) = value, adoptedObjCSuperResults.contains(site) { return "self" }
            // A whole aggregate is not the scalar word read from the send.
            // Check before name-based idioms too: an ObjC selector may contain
            // a Swift helper's spelling without having its scalar result.
            if case .callResult(let site) = value, nonScalarObjCResultSites.contains(site), site != definingSite {
                return unknownRenderedValue()
            }
            if depth < 8, case .binary(.bitAnd, let inner, .immediate(let mask)) = value,
               mask & 1 == 1, isBooleanValued(inner) {
                return renderValue(inner, depth: depth + 1)
            }
            if depth < 8, let boolean = renderBoolean(value, negated: false, depth: depth) {
                return boolean
            }
            switch value {
            case .genericMetadata(let name):
                return "type metadata for \(name)"
            case .selfIsaSnapshot where entryHoldsClassMetatype:
                // The dynamic class: a subclass's metadata where the
                // caller passed one, never the declaring class by name.
                return Self.dynamicSelfTypeName
            case .unknown, .callResultHigh, .loadedBits, .loadedThrough, .loadedFrom, .selfIsaSnapshot, .genericWitnessTable,
                 .existentialWitnessTable:
                // A String result's second word alone is no source value, nor
                // is a word read through a loaded pointer (a call through one
                // is named by its target, `annotateIndirectControlFlowTargets`).
                return unknownRenderedValue()
            case .binary(.subtract, let lhs, _) where ValueTracer.containsFrame(lhs) && Self.sizeIsUnknown(value):
                // A dynamic stack allocation of an unknown size, `sub x8, sp,
                // x8; mov sp, x8` with x8 a value-witness size: the tracer
                // keeps it to bound what the buffer reaches, but `local_120
                // - ((? + 15) & -16)` names nothing. A size it knows
                // (`local_30 - ((arg0 + 1) << 4)`) still renders.
                return unknownRenderedValue()
            case .immediate(let v):
                return Self.renderImmediate(v)
            case .argument(let index):
                return "arg\(index)"
            case .callError(let site):
                return Self.callErrorName(site, among: analysis.callErrorSites)
            case .callThrew:
                // A flag, never a value (`sanitizeValue` drops it first).
                return unknownRenderedValue()
            case .local(let id):
                return Self.inductionVariableName(id)
            case .awaitResult(let ordinal):
                return Self.awaitResultName(ordinal)
            case .asyncContext, .asyncCalleeContext, .asyncResumeParent, .asyncContextSlot:
                // Sanitised to `.unknown` before rendering; plumbing, not a value.
                return unknownRenderedValue()
            case .address(let a):
                return resolver.name(at: a) ?? objcIndex?.classObjectNames[a] ?? "0x" + String(a, radix: 16)
            case .loaded(let a):
                // Sanitised above, so a surviving `.loaded` always has a name.
                return resolver.loadedName(at: a) ?? unknownRenderedValue()
            case .frame(let offset):
                // A frame-relative address: a local's address being passed
                // (inout/indirect). Named by frame offset, the way a disassembler
                // names stack slots.
                guard offset != 0 else { return "sp" }
                let magnitude = String(abs(offset), radix: 16)
                return offset < 0 ? "local_\(magnitude)" : "frame_\(magnitude)"
            case .selfPointer:
                return receiverName
            case .selfField(let offset):
                // `&self.breed`, when the field is nameable; otherwise the raw
                // offset, which is still true.
                guard let name = fieldName(at: offset, bytes: 0) else {
                    return "&\(receiverName)+0x\(String(offset, radix: 16))"
                }
                return "&\(fieldPath(name))"
            case .selfFieldValue(offset: 0) where selfEnumType != nil:
                // The tag of a no-payload enum is the value itself.
                return "self"
            case .selfFieldValue(let offset):
                // Part of a field is not the field: a four-byte read at
                // `fCurPos + 80` rendered `self->fCurPos`. Every such value
                // starts at a load of this offset in this function, so when
                // those loads agree on a width it is the range read; when
                // they do not, the start alone is shown.
                if let fieldMap {
                    let widths = selfFieldReadWidths[offset] ?? []
                    if widths.count == 1, let width = widths.first,
                       case .success(.part(let name, let partType, let subOffset, let bytes)) =
                        fieldMap.lookup(offset: offset, bytes: width) {
                        return fieldPath(memberPath(name, type: partType, subOffset: subOffset, bytes: bytes))
                    }
                    if widths.count != 1,
                       case .success(.part(let name, _, let subOffset, _)) = fieldMap.lookup(offset: offset, bytes: 1),
                       subOffset > 0 {
                        return fieldPath("\(name)[\(subOffset)...]")
                    }
                }
                guard let name = fieldName(at: offset, bytes: 1) else {
                    return "\(receiverName)[0x\(String(offset, radix: 16))]"
                }
                return fieldPath(name)
            case .selfVTableMethod(let offset):
                // A bare method pointer (rarely rendered on its own — the call it
                // feeds is named at the dispatch site). Name it when resolvable.
                return resolveVTableMethod(offset).map { "\($0)" } ?? unknownRenderedValue()
            case .argumentField(let argument, let offset):
                return argumentFieldName(argument: argument, offset: offset)
            case .arrayLiteral(let site, let count):
                return renderArrayLiteral(site: site, count: count, depth: depth)
            case .typedErrorBuffer:
                // A pointer no source value names.
                return unknownRenderedValue()
            case .tupleResultBuffer(let element):
                return "&result.\(element)"
            case .stackBuffer(let site):
                guard let number = stackBufferNumbers[site] else { return unknownRenderedValue() }
                return "buffer\(number)"
            case .indirectResultPointer:
                // The caller-owned buffer this function returns into.
                return "&result"
            case .indirectResultField(let offset):
                if let layout = returnLayout,
                   let field = layout.fields.first(where: { $0.offset == offset }) {
                    return "&result.\(field.name)"
                }
                return "&result+0x\(String(offset, radix: 16))"
            case .indirectCallResultWord(let site, let offset):
                // A word of a callee's indirect result, read back from the frame
                // slot it was returned into: `r0.field` (the call bound once at
                // its site) when the callee's result type is laid out here, else
                // the raw offset.
                guard depth < 6 else { return unknownRenderedValue() }
                let call = boundResultSites[site] ?? renderValue(.callResult(site), depth: depth + 1)
                // A generic result bound to a word-sized integer is that
                // integer, whole: its buffer is the one word.
                if wordSizedGenericResults.contains(site) { return call }
                if let callee = calleeByAddress[site],
                   let type = Self.swiftReturnTypeName(ofDemangled: callee),
                   let layout = Self.completeValueLayout(of: type, fieldMaps: typeFieldMaps, classTypeIndex: classTypeIndex),
                   case .success(let hit) = layout.lookup(offset: offset, bytes: 8) {
                    switch hit {
                    case .whole(let name, _): return "\(call).\(name)"
                    case .part(let name, _, _, _): return "\(call).\(name)"
                    case .spans: break
                    }
                }
                return "\(call)[0x\(String(offset, radix: 16))]"
            case .select(let condition, let whenTrue, let whenFalse):
                guard depth < 8 else { return unknownRenderedValue() }
                let c = renderValue(condition, depth: depth + 1)
                let t = renderValue(whenTrue, depth: depth + 1)
                let f = renderValue(whenFalse, depth: depth + 1)
                return "(\(c) ? \(t) : \(f))"
            case .binary(let op, let lhs, let rhs):
                guard depth < 8 else { return unknownRenderedValue() }
                // A String object word: the literal sits 32 bytes past the
                // address. The address itself is never named; what is there is
                // some other string.
                if let address = Self.largeStringObjectAddress(value) {
                    return resolver.swiftLargeStringLiteral(objectAddress: address)
                        ?? "(0x\(String(address, radix: 16)) | 0x8000000000000000)"
                }
                // A single-register optional compared against 0 is a nil check:
                // `r != 0` reads `r != nil`. Only when the other operand's
                // recovered type is `.optional` (a reference optional we seeded),
                // so an ordinary integer `!= 0` is untouched.
                if op == .equal || op == .notEqual {
                    for (opt, zero) in [(lhs, rhs), (rhs, lhs)] {
                        guard case .immediate(0) = zero,
                              TypeInference.typeOf(opt, arguments: argumentTypes).category == .optional
                        else { continue }
                        return "(\(renderValue(opt, depth: depth + 1)) \(op.symbol) nil)"
                    }
                }
                // In a float-valued binary, a bare immediate operand is an IEEE
                // bit pattern — render it as its decimal per the function's
                // precision, not as a 16-digit integer. Not for a bit-level
                // operator: it works on a value reinterpreted as an integer
                // (`fmov x8, d0; lsr x8, x8, #52`), and its literals are shift
                // counts and masks. As floats they rendered `(arg0 >> 2.57e-322)`
                // for `>> 52`.
                let bitLevel: [AbstractBinaryOperator] = [
                    .bitAnd, .bitOr, .bitXor, .shiftLeft, .shiftRight, .arithmeticShiftRight,
                ]
                let floatType: String? = switch bitLevel.contains(op) ? nil : floatWidth(lhs) ?? floatWidth(rhs) {
                case 64?: "Swift.Double"
                case 32?: "Swift.Float"
                default: nil
                }
                func operand(_ value: AbstractValue) -> String {
                    if let floatType, case .immediate(let bits) = value,
                       let decimal = Self.renderTypedConstant(bits: bits, type: floatType) {
                        return decimal
                    }
                    // A signed order reads its constant as a signed number: a
                    // 32-bit compare against -100000 sign-extends it to
                    // 0xfffffffffffe7960, which is that value.
                    if [.less, .lessEqual, .greater, .greaterEqual].contains(op), case .immediate(let bits) = value,
                       Int64(bitPattern: bits) < 0, Int64(bitPattern: bits) >= Int64(Int32.min) {
                        return String(Int64(bitPattern: bits))
                    }
                    return renderValue(value, depth: depth + 1)
                }
                // `0 - x` is unary negation — the shape the compiler emits for a
                // `-x` with no dedicated negate. (`x - 0` never occurs; the tracer
                // folds the identity.)
                if op == .subtract, case .immediate(0) = lhs {
                    return "-\(operand(rhs))"
                }
                // `udiv`: a plain `/` or `%` only when the dividend is a proven
                // UInt; otherwise the U1 marker, never the signed operator it
                // disagrees with at every negative input.
                if op == .unsignedDivide || op == .unsignedRemainder {
                    let proven = TypeInference.typeOf(lhs, arguments: argumentTypes).isUnsignedInteger
                    let symbol = proven ? op.symbol : op.symbol + "\u{1D41}"
                    return "(\(operand(lhs)) \(symbol) \(operand(rhs)))"
                }
                // Normalize `const op var` to `var mirror(op) const` so a
                // comparison reads like source; only when the right side isn't
                // itself a constant (so `const op const` is left as-is).
                if case .immediate = lhs, case .immediate = rhs {
                    // both constant — no reordering
                } else if case .immediate = lhs, let mirror = mirroredComparison(op) {
                    return "(\(operand(rhs)) \(mirror.symbol) \(operand(lhs)))"
                }
                return "(\(operand(lhs)) \(op.symbol) \(operand(rhs)))"
            case .unary(.floatResult, let operand):
                return renderValue(operand, depth: depth)
            case .unary(let op, let operand):
                guard depth < 8 else { return unknownRenderedValue() }
                let inner = renderValue(operand, depth: depth + 1)
                switch op {
                case .negate: return "-\(inner)"
                case .bitwiseNot: return "~\(inner)"
                case .byteSwap(let bits): return "byteSwap\(bits)(\(inner))"
                case .leadingZeros(let bits): return "leadingZeros\(bits)(\(inner))"
                case .leadingSignBits(let bits): return "leadingSignBits\(bits)(\(inner))"
                case .bitReverse(let bits): return "bitReverse\(bits)(\(inner))"
                case .squareRoot: return "sqrt(\(inner))"
                case .absoluteValue: return "abs(\(inner))"
                case .toFloat(let bits):
                    // `scvtf` converts its operand as signed. An operand typed
                    // unsigned reads as unsigned in `Double(x)`, wrong for
                    // every value with its top bit set: `Double(Int(bitPattern:
                    // x))` of a UInt rendered `Double(arg0)`. The mirror of
                    // `unsignedToFloat` below.
                    let type = bits == 64 ? "Double" : bits == 32 ? "Float" : "Float\(bits)"
                    let operandType = TypeInference.typeOf(operand, arguments: argumentTypes)
                    if operandType.isUnsignedInteger {
                        let width = operandType.width ?? 64
                        return "\(type)(Int\(width == 64 ? "" : String(width))(bitPattern: \(inner)))"
                    }
                    return "\(type)(\(inner))"
                case .unsignedToFloat(let bits):
                    // `Double(x)` converts a UInt as unsigned, and a value whose
                    // bit 63 is clear the same either way; anything else is
                    // spelled as its bits read unsigned.
                    let type = bits == 64 ? "Double" : bits == 32 ? "Float" : "Float\(bits)"
                    let clear: Bool = switch operand {
                    case .binary(.bitAnd, _, .immediate(let mask)), .immediate(let mask): mask <= UInt64(Int64.max)
                    default: TypeInference.typeOf(operand, arguments: argumentTypes).isUnsignedInteger
                    }
                    return clear ? "\(type)(\(inner))" : "\(type)(UInt(bitPattern: \(inner)))"
                case .toInteger(let signed, let bits):
                    return "\(signed ? "Int" : "UInt")\(bits == 64 ? "" : String(bits))(\(inner))"
                case .bitPattern(let bits):
                    // A proven float of this width reads `a.bitPattern`; a
                    // value not known to be a float is its own bits. A float
                    // of another or an unknown width read whole is neither.
                    let type = TypeInference.typeOf(operand, arguments: argumentTypes)
                    if let width = floatWidth(operand) ?? (type.category == .floatingPoint ? type.width ?? 0 : nil) {
                        // Member access binds tighter than a prefix operator:
                        // the bits of -x are (-x).bitPattern, not -x.bitPattern.
                        // Classify the rendered receiver because passthrough
                        // calls can expose a prefix from a different IR node.
                        let prefix = inner.first.map { "-+!~&*".contains($0) } ?? false
                        let receiver = prefix ? "(\(inner))" : inner
                        return width == bits ? "\(receiver).bitPattern" : unknownRenderedValue()
                    }
                    return inner
                case .floatFromBits(let bits):
                    // The tracer folds a float's own bits back to it. A field
                    // declared as this float, copied through a general register
                    // (-Onone `ldr x8, [x20, #0x10]; str x8, [sp]; ldr d1, [sp]`),
                    // is that float too. What is left is an integer's bits.
                    if case .selfFieldValue(let offset) = operand,
                       fieldInfo(at: offset, bytes: bits / 8)?.type == (bits == 64 ? "Sd" : "Sf") {
                        return inner
                    }
                    let type = bits == 64 ? "Double" : bits == 16 ? "Float16" : "Float"
                    let pattern: String
                    if bits == 16 { pattern = "UInt16(truncatingIfNeeded: \(inner))" }
                    else if case .unary(.bitPattern(let source), _) = operand, source < bits {
                        pattern = "UInt\(bits)(\(inner))"
                    } else if case .binary(.bitAnd, .unary(.bitPattern(let source), _), _) = operand, source < bits {
                        pattern = "UInt\(bits)(\(inner))"
                    } else if case .binary(.bitAnd, .unary(.bitPattern(let source), _), _) = operand, source > bits {
                        pattern = "UInt\(bits)(truncatingIfNeeded: \(inner))"
                    } else { pattern = inner }
                    return "\(type)(bitPattern: \(pattern))"
                case .floatConstant(let bits):
                    guard case .immediate(let pattern) = operand else { return unknownRenderedValue() }
                    return Self.renderFloatingConstant(bits: pattern, width: bits, explicitWidth: true) ?? unknownRenderedValue()
                case .floatResult: return inner
                case .resultField(let path): return "\(inner).\(path)"
                }
            case .aggregate(let values):
                // A multi-word result's two words together: the call.
                if values.count == 2, case .callResult(let site) = values[0], values[1] == .callResultHigh(site),
                   multiWordResultSites.contains(site) {
                    let saved = wholeResultSite
                    wholeResultSite = site
                    defer { wholeResultSite = saved }
                    return renderValue(values[0], depth: depth)
                }
                // One lane is a scalar a call preserved the low half of
                // (`callPreservedVectorValue`); its high lane is unknown.
                let lanes = values.count == 1 ? values + [.unknown] : values
                return "(" + lanes.map { renderValue($0, depth: depth + 1) }.joined(separator: ", ") + ")"
            case .callResult(let addr):
                // x0 after a call whose result spans registers is one part of
                // it: `mkPair(x).a + 2` read `(mkPair(x) + 2)`.
                if multiWordResultSites.contains(addr), addr != definingSite, addr != wholeResultSite {
                    return unknownRenderedValue()
                }
                // A call bound to a name for its field reads is that name
                // everywhere, so it is never spelled out a second time.
                if let name = boundResultSites[addr], addr != definingSite { return name }
                let inner = argumentsByAddress[addr] ?? []
                func unresolved() -> String {
                    if trackReturnRendering { unknownRenderCount += 1 }
                    return "/* unresolved call @ 0x\(String(addr, radix: 16)) */ ?"
                }
                // Deeply nested message chains (`[[[[self a] b] c] d]`) are common
                // in framework code; a shallow cap turns the tail into `unresolved`.
                // callResult references cannot cycle — a call's arguments are fully
                // computed before it runs — so this bound only limits line length,
                // never termination. Kept below the depth-8 expression cap.
                guard depth < 6, let callee = calleeByAddress[addr] else { return unresolved() }
                // The retain/autorelease family returns its argument: unwrap it.
                // With nothing tracked at the call the argument is unknown, and
                // so is what it returns; the call itself is resolved, so it is
                // no `unresolved call`.
                if !unprovenARCSites.contains(addr), DisassembledFunction.returnsItsArgument(callee) {
                    return inner.first.map { renderValue($0, depth: depth + 1) } ?? unknownRenderedValue()
                }
                if DisassembledFunction.isUniquenessCheck(callee) {
                    let object = inner.first.map { renderValue($0, depth: depth + 1) } ?? unknownRenderedValue()
                    return "isKnownUniquelyReferenced(\(object))"
                }
                // The rest of the runtime bookkeeping returns nothing a source
                // value could be (`swift_release`, `swift_beginAccess` are void):
                // x0 after one is not a value to name.
                if isRuntimeNoise(callee, at: addr) { return unknownRenderedValue() }
                // The mangled-name metadata helper fetches the type its
                // second argument spells: `type metadata for MN.Box<Swift.Int>`,
                // not `__swift_instantiateConcreteTypeFromMangledNameV2(0x8008, 0xde8)`.
                if callee == Self.mangledNameMetadataHelperName, inner.count >= 2,
                   case .address(let pair) = sanitizeValue(inner[1]),
                   let type = MangledNamePair.typeName(at: pair, in: resolver.machO, fixups: resolver.chainedFixups) {
                    return "type metadata for \(type)"
                }
                // `_finalizeUninitializedArray(array)` IS the array — render its
                // argument, which carries the recovered elements.
                if callee.contains("_finalizeUninitializedArray"), let first = inner.first {
                    return renderValue(first, depth: depth + 1)
                }
                // Any other array-literal runtime call collapses to `[…]`.
                if let literal = DisassembledFunction.arrayLiteralPlaceholder(callee: callee) {
                    return literal
                }
                // A vtable dispatch to one of `self`'s own getters is the property
                // access it reads — `self.x` — not a method call with stale args.
                if let access = selfAccessors[callee], access.isGetter {
                    return "self.\(access.property)"
                }
                // Checked-cast / safe-category helpers return their operand
                // unchanged; unwrap to that operand so the cast doesn't bury the
                // value. The operand index is explicit per helper, never guessed.
                if let index = DisassembledFunction.castPassthroughIndex(of: callee),
                   index < inner.count {
                    return renderValue(inner[index], depth: depth + 1)
                }
                // `objc_alloc(cls)` is `[cls alloc]`, so the argument is the
                // receiver as-is.
                //
                // It is NOT re-attributed to whatever produced that class.
                // `objc_opt_class(x)` is `[x class]`, so
                // `objc_alloc(objc_opt_class(x))` is `[[x class] alloc]`, and
                // rendering it `[x alloc]` drops a real call. Measured, because
                // the lowering is the reverse of what it looks like:
                //
                //   [self alloc]        (self is a Class)    -> objc_alloc(self)
                //   [[self class] alloc] (self is an instance) -> objc_alloc(objc_opt_class(self))
                //
                // So the composed form is exactly the case where `[x alloc]` is
                // wrong — and in an instance method it is not even valid ObjC,
                // since `alloc` is a class method. Nesting renders the `class`
                // call on its own, which is both true and what the source said.
                if let idiom = objcRuntimeIdiom(callee: callee, arguments: inner, depth: depth) {
                    return idiom
                }
                let callValues = normalizedArguments(callee: callee, values: inner, at: addr)
                let rawArguments: [String] = renderArguments(callValues, depth: depth + 1, site: addr)
                // A dynamic cast reads its target type from the metadata argument
                // that the plumbing strip would remove, so match it on the raw
                // arguments first — this is what lets `return x as? T` render as a
                // cast rather than the raw `swift_dynamicCast…(…)` call.
                if let cast = DisassembledFunction.swiftCastIdiom(callee: callee, arguments: rawArguments) {
                    return cast
                }
                // Strip the implicit generic plumbing from the rendered arguments
                // here, where they are still a clean per-argument list — the
                // string-level fold can't, because a demangled closure/`throws`
                // type embeds unbalanced parentheses that defeat its parser.
                let arguments = DisassembledFunction.strippingGenericPlumbing(rawArguments)
                if let send = DisassembledFunction.MessageSend(
                    callee: callee, arguments: arguments, takesCommand: !directObjCSites.contains(addr)) {
                    return send.rendered
                }
                let parts = selfValueBySite[addr].map { ["self: \(renderValue($0, depth: depth + 1))"] } ?? []
                return "\(displayCallee(callee, at: addr))(\((parts + arguments).joined(separator: ", ")))"
            }
        }

        /// The literal a `String(_builtinStringLiteral:utf8CodeUnitCount:isASCII:)`
        /// call builds, read as exactly its byte count. Named as a C string,
        /// the pointer printed only printable ASCII and cut it after 48
        /// characters, so at -Onone `"\u{7}ring "` and `"café "` showed an
        /// address, and a 60-byte literal `"…charac…"`, which the
        /// interpolation fold then printed as the string.
        func builtinStringLiteral(_ values: [AbstractValue], site: UInt64) -> String? {
            guard values.count == 3, let callee = calleeByAddress[site],
                  callee.hasPrefix(Self.builtinStringLiteralInit),
                  case .address(let address) = values[0], case .immediate(let count) = values[1],
                  case .immediate(let isASCII) = values[2], isASCII <= 1, count < 1 << 32
            else { return nil }
            return resolver.swiftStringLiteral(at: address, count: Int(count), isASCII: isASCII == 1)
        }

        // Render an argument list, collapsing the two-register pairs that encode
        // a Swift small string into a single quoted literal.
        func renderArguments(_ values: [AbstractValue], depth: Int, site: UInt64? = nil) -> [String] {
            var parts = renderArgumentList(values, depth: depth, site: site)
            if let site, parts.count == values.count, let literal = builtinStringLiteral(values, site: site) {
                parts[0] = literal
            }
            return parts
        }

        func renderArgumentList(_ values: [AbstractValue], depth: Int, site: UInt64?) -> [String] {
            // A laid-out site: each slot is one parameter of a known type, so a
            // constant renders as that type and no pair is a small string.
            /// A large literal's two words, (count and flags, object), as one
            /// string when the count is the literal's length.
            func largeString(at index: Int) -> String? {
                guard index + 1 < values.count, case .immediate(let countAndFlags) = values[index],
                      let address = Self.largeStringObjectAddress(values[index + 1])
                else { return nil }
                return resolver.swiftLargeStringLiteral(
                    objectAddress: address, count: Int(countAndFlags & 0x0000_FFFF_FFFF_FFFF))
            }
            if let types = site.flatMap({ laidOutTypes[$0] }), types.count == values.count {
                var parts: [String] = []
                var index = 0
                while index < values.count {
                    // A String slot's two words, kept only when they spell a
                    // literal or are one String field's.
                    if case .aggregate(let words) = values[index], words.count == 2,
                       Self.twoWordStringTypes.contains(types[index]) {
                        parts.append(swiftStringLiteral(words[0], words[1])
                            ?? selfStringField(words[0], words[1])
                            ?? stringCallResult(words[0], words[1]).map { renderValue(.callResult($0), depth: depth + 1) }
                            ?? unknownRenderedValue())
                        index += 1
                        continue
                    }
                    // An Optional scalar's payload and tag: `nil`, or the payload
                    // as its own type.
                    if case .aggregate(let words) = values[index], words.count == 2,
                       let payload = Self.optionalScalarPayload(ofParameterType: types[index]) {
                        if words[1] == .immediate(1) {
                            parts.append("nil")
                        } else if case .immediate(let bits) = words[0],
                                  let constant = Self.renderTypedConstant(bits: bits, type: payload.type) {
                            parts.append(constant)
                        } else {
                            parts.append(renderValue(Self.floatingPointValue(words[0], type: payload.type), depth: depth))
                        }
                        index += 1
                        continue
                    }
                    if let literal = largeString(at: index) {
                        parts.append(literal)
                        index += 2
                        continue
                    }
                    if case .immediate(let bits) = values[index],
                       let constant = Self.renderTypedConstant(bits: bits, type: types[index]) {
                        parts.append(constant)
                    } else {
                        let rendered = renderValue(Self.floatingPointValue(values[index], type: types[index]), depth: depth)
                        parts.append(DisassembledFunction.sourceMetatypeArgument(rendered, parameterType: types[index]) ?? rendered)
                    }
                    index += 1
                }
                // A typed fixed part (a declared variadic's) is still followed
                // by variadic arguments no one counted.
                if let site, unprovenVariadicSites.contains(site) { parts.append("…") }
                return parts
            }
            var parts: [String] = []
            var index = 0
            while index < values.count {
                if let literal = largeString(at: index) {
                    parts.append(literal)
                    index += 2
                } else if index + 1 < values.count,
                   case .immediate(let lo) = values[index],
                   case .immediate(let hi) = values[index + 1],
                   let string = ValueTracer.decodeSmallString(lo: lo, hi: hi) {
                    parts.append("\"\(ReferenceResolver.escapedLiteralText(string))\"")
                    index += 2
                } else {
                    parts.append(renderValue(values[index], depth: depth))
                    index += 1
                }
            }
            if let site, unprovenVariadicSites.contains(site) { parts.append("…") }
            return parts
        }
        func renderArguments(_ values: [AbstractValue], depth: Int) -> String {
            renderArguments(values, depth: depth).joined(separator: ", ")
        }

        func callExpression(
            callee: String, values: [AbstractValue], depth: Int = 0, site: UInt64? = nil, selfText: String? = nil
        ) -> String {
            // Same rewrite as the nested path: a runtime helper that is an exact
            // lowering of a source send renders as that send, whether it is the
            // statement itself or an argument to one.
            if let idiom = objcRuntimeIdiom(callee: callee, arguments: values, depth: depth) {
                return idiom
            }
            let arguments: [String] = renderArguments(
                normalizedArguments(callee: callee, values: values, at: site), depth: depth, site: site
            )
            if let send = DisassembledFunction.MessageSend(
                callee: callee, arguments: arguments, takesCommand: !(site.map(directObjCSites.contains) ?? false)) {
                return send.rendered
            }
            // A value method's `self` words show on every path that renders
            // the call: the exits passed none, and the 9 in x2 vanished from
            // `return W.take(?)`. Only those words: an x20 `self` the tracer
            // records for a site stays on the paths that already showed it.
            let selfText = selfText ?? site.flatMap { valueSelfBySite[$0] }.map { renderValue($0, depth: depth + 1) }
            let parts = (selfText.map { ["self: \($0)"] } ?? []) + arguments
            return "\(site.map { displayCallee(callee, at: $0) } ?? DisassembledFunction.strippedCallee(callee))(\(parts.joined(separator: ", ")))"
        }

        func fieldWrite(
            _ access: SelfFieldAccess,
            field: (names: [String], type: String?)
        ) -> String {
            // A pair store writes a tuple of fields only when each register
            // fills one whole field: `stp x2, x3, [x0, #8]` over a 12-byte
            // `_e` and a 4-byte `_f` covers both exactly, yet x2 is only the
            // first 8 bytes of `_e`, and it rendered
            // `(self->_e, self->_f) = (arg0, arg1)`.
            if field.names.count > 1, let stored = access.storedValues, stored.count == field.names.count,
               let fieldMap, access.bytes % stored.count == 0,
               field.names.indices.allSatisfy({ index in
                   let width = access.bytes / stored.count
                   guard case .success(.whole(let name, _)) =
                           fieldMap.lookup(offset: access.offset + index * width, bytes: width)
                   else { return false }
                   return name == field.names[index]
               }) {
                let values = stored.map(sanitizeValue)
                if values.allSatisfy({ $0 != .unknown }) {
                    let paths = field.names.map(fieldPath).joined(separator: ", ")
                    let rendered = values.enumerated().map { index, value in
                        let width = access.bytes / values.count
                        if case .success(.whole(_, let type)) =
                            fieldMap.lookup(offset: access.offset + index * width, bytes: width) {
                            return renderValue(floatingFieldValue(value, mangledType: type) ?? value, depth: 0)
                        }
                        return unknownRenderedValue()
                    }.joined(separator: ", ")
                    return "(\(paths)) = (\(rendered))"
                }
            }
            let name = field.names.count == 1
                ? field.names[0] : "{\(field.names.joined(separator: ", "))}"
            let path = fieldPath(name)
            // A store into part of one field holds a piece of its value, and
            // one `stp` that fills a two-word field holds both words, so the
            // first word alone is not the field's value: `name = "a  b"`
            // (`stp x8, x9, [x20, #0x10]`) rendered `self.name = 0x62202061`.
            // A part is written to its byte range (`self.pair[0..<8] = x`); a
            // String's two words are shown only when they spell a literal.
            // A value this object's own fields held is shown as the range it
            // was read from: a struct copied in pieces reads
            // `self->fPrvPos[32..<48] = self->fCurPos[32..<48]`.
            func ownFieldRange(_ value: AbstractValue, bytes: Int) -> String? {
                guard case .selfFieldValue(let offset) = value, let fieldMap else { return nil }
                switch fieldMap.lookup(offset: offset, bytes: max(bytes, 1)) {
                case .success(.whole(let name, _)): return fieldPath(name)
                case .success(.part(let name, let partType, let subOffset, let bytes)):
                    return fieldPath(memberPath(name, type: partType, subOffset: subOffset, bytes: bytes))
                default: return nil
                }
            }
            if field.names.count == 1, let fieldMap {
                switch fieldMap.lookup(offset: access.offset, bytes: max(access.bytes, 1)) {
                case .success(.part(let partName, let partType, let subOffset, let bytes)):
                    let partPath = fieldPath(memberPath(partName, type: partType, subOffset: subOffset, bytes: bytes))
                    guard let rawValue = access.storedValue, sanitizeValue(rawValue) != .unknown
                    else { return "\(partPath) = …" }
                    let value = sanitizeValue(rawValue)
                    if let source = ownFieldRange(value, bytes: access.bytes) { return "\(partPath) = \(source)" }
                    guard access.bytes <= 8 else { return "\(partPath) = …" }
                    return "\(partPath) = \(renderValue(value, depth: 0))"
                case .success(.whole(_, let type)) where access.bytes > 8:
                    // An `stp` gives two words; one wide register (`str q0`) one value.
                    let words = (access.storedValues ?? access.storedValue.map { [$0] } ?? []).map(sanitizeValue)
                    // Every byte zeroed (`stp xzr, xzr`, or `str q0` after
                    // `movi v0.2d, #0`).
                    if !words.isEmpty, words.allSatisfy(Self.isAllZero),
                       !Self.twoWordStringMangledTypes.contains(type) {
                        return "\(path) = 0"
                    }
                    if Self.twoWordStringMangledTypes.contains(type), words.count == 2,
                       let literal = swiftStringLiteral(words[0], words[1]) {
                        return "\(path) = \(literal)"
                    }
                    // Both words read from consecutive words of one field.
                    if words.count == 2, case .selfFieldValue(let low) = words[0],
                       words[1] == .selfFieldValue(offset: low + 8),
                       let source = ownFieldRange(words[0], bytes: access.bytes) {
                        return "\(path) = \(source)"
                    }
                    if words.count == 1, let first = words.first,
                       let source = ownFieldRange(first, bytes: access.bytes) {
                        return "\(path) = \(source)"
                    }
                    return "\(path) = …"
                default:
                    break
                }
            }
            // A pair store over several fields that is no tuple of them holds
            // two values, and the first is not the span's: `stp x2, x9` over
            // `_c` and `_d`, x9 unknown, rendered `self->{_c, _d} = arg0`.
            // A store over several fields whose every byte is zero holds the
            // one value the whole span then holds: `movi v0.2d, #0; stur q0`
            // over four ints read `= (0, 0)`, the register's two words, and
            // a pair of them `= …`.
            if field.names.count > 1,
               let words = access.storedValues ?? access.storedValue.map({ [$0] }),
               !words.isEmpty, words.map(sanitizeValue).allSatisfy(Self.isAllZero) {
                return "\(path) = 0"
            }
            if field.names.count > 1, access.storedValues != nil { return "\(path) = …" }
            guard let rawValue = access.storedValue else { return "\(path) = …" }
            let value = sanitizeValue(rawValue)
            guard value != .unknown else { return "\(path) = …" }
            // A value this object's own fields held, forwarded through a
            // register from an earlier store, is as wide as this store: q0
            // forwarded from a 16-byte store into four ints read `self->_v`,
            // the 4-byte field at its offset.
            if case .selfFieldValue(let source) = value, let fieldMap {
                switch fieldMap.lookup(offset: source, bytes: max(access.bytes, 1)) {
                case .success(.whole(let name, _)): return "\(path) = \(fieldPath(name))"
                case .success(.part(let name, let partType, let subOffset, let bytes)):
                    return "\(path) = \(fieldPath(memberPath(name, type: partType, subOffset: subOffset, bytes: bytes)))"
                case .success(.spans(let names)):
                    return "\(path) = \(fieldPath("{\(names.joined(separator: ", "))}"))"
                case .failure:
                    return "\(path) = …"
                }
            }

            // The canonical compiler shape for `_count += delta` is load/add/
            // store. Preserve that source operator instead of spelling a noisy
            // self-assignment.
            if case .binary(let op, let lhs, let rhs) = value,
               case .selfFieldValue(let offset) = lhs, offset == access.offset,
               op == .add || op == .subtract {
                return "\(path) \(op == .add ? "+=" : "-=") \(renderValue(rhs, depth: 0))"
            }
            if objcFieldSyntax, field.type == "B", case .immediate(let raw) = value, raw <= 1 {
                return "\(path) = \(raw == 0 ? "NO" : "YES")"
            }
            let typed = field.type.flatMap { floatingFieldValue(value, mangledType: $0) } ?? value
            return "\(path) = \(renderValue(typed, depth: 0))"
        }

        /// A Swift function returning a struct of integer scalars of 9 to 16
        /// bytes, so in x0 and x1, whose two words at the `ret` are one whole
        /// field of self of that same type, returns that field:
        /// `FieldWrites.pairCopy` (`ldp x0, x1, [x20, #0x20]; ret`) is
        /// `return self.pair`. The field's type, resolved from its record,
        /// must be the return type, so a field of another two-word type is not
        /// claimed.
        func swiftTwoWordFieldReturn(at address: UInt64, type: String) -> String? {
            guard let returned = typeFieldMaps[type], Self.returnsInTwoIntegerRegisters(returned),
                  let low = analysis.exitValues[address].map(sanitizeValue),
                  let high = analysis.exitYieldValues[address].map(sanitizeValue),
                  case .selfFieldValue(let offset) = low, high == .selfFieldValue(offset: offset + 8),
                  let lookup = fieldMap?.lookup(offset: offset, bytes: 16),
                  case .success(.whole(let name, _)) = lookup,
                  fieldMap?.fieldTypeNames[name] == type
            else { return nil }
            return fieldPath(name)
        }

        /// A method that returns a struct of two words in x0 and x1, both
        /// words of one whole 16-byte field of self, returns that field:
        /// `ldp x8, x1, [x0, #0x30]; mov x0, x8; ret` in
        /// `-[TTLogicalScreen cursorPosition]` is `return
        /// self->_cursorPosition`. The return path otherwise proves x0 alone.
        func twoWordFieldReturn(at address: UInt64) -> String? {
            guard let encoding = function.objcMethod?.typeEncoding,
                  let type = ObjCArgumentABI.returnType(encoding: encoding),
                  case .composite(let size)? = ObjCArgumentABI.aggregate(type), size > 8,
                  let low = analysis.exitValues[address].map(sanitizeValue),
                  let high = analysis.exitYieldValues[address].map(sanitizeValue),
                  case .selfFieldValue(let offset) = low, high == .selfFieldValue(offset: offset + 8),
                  case .success(.whole(let name, _))? = fieldMap?.lookup(offset: offset, bytes: 16)
            else { return nil }
            return fieldPath(name)
        }

        /// A paired store that is no tuple of whole fields, as a tuple of what
        /// each register writes: `stp w3, w4, [x0, #0x10]` over the last four
        /// bytes of a 12-byte `_e` and all of `_f` named no field and was
        /// dropped; it is `(self->_e[8..<12], self->_f) = (…, arg1)`. Nil when
        /// the store is already a tuple of whole fields, or when a register's
        /// bytes name no field or part of one.
        func registerWrite(_ access: SelfFieldAccess) -> String? {
            // One 16-byte vector register is two eight-byte lanes, and a
            // store of it that starts inside one field and ends in the next
            // is written lane by lane the same way: `dup v0.2d, x2;
            // stur q0, [x0, #0x18]` over `_s.y` and `_t` printed nothing.
            let lanes: [AbstractValue]? = access.storedValues == nil && access.bytes == 16
                ? (access.storedValue.flatMap { value -> [AbstractValue]? in
                    if case .aggregate(let words) = value, words.count == 2 { return words }
                    return nil
                } ?? [.unknown, .unknown])
                : nil
            guard let stored = access.storedValues ?? lanes, stored.count == 2, access.bytes % 2 == 0, let fieldMap
            else { return nil }
            if let field = fieldInfo(at: access.offset, bytes: access.bytes),
               field.names.count == 1 || fieldWrite(access, field: field).hasPrefix("(") {
                return nil
            }
            let width = access.bytes / 2
            var targets: [String] = [], values: [String] = []
            for (index, stored) in stored.enumerated() {
                switch fieldMap.lookup(offset: access.offset + index * width, bytes: width) {
                case .success(.whole(let name, _)):
                    targets.append(fieldPath(name))
                case .success(.part(let name, let partType, let subOffset, let bytes)):
                    targets.append(fieldPath(memberPath(name, type: partType, subOffset: subOffset, bytes: bytes)))
                default:
                    return nil
                }
                // A value this object's own field held is named by the
                // register's width: x2 forwarded from an 8-byte store into the
                // 24-byte `_a` is `self->_a[0..<8]`, not `self->_a`.
                let value = sanitizeValue(stored)
                if case .selfFieldValue(let source) = value,
                   case .success(let hit) = fieldMap.lookup(offset: source, bytes: width) {
                    switch hit {
                    case .whole(let name, _):
                        values.append(fieldPath(name))
                        continue
                    case .part(let name, let partType, let subOffset, let bytes):
                        values.append(fieldPath(memberPath(name, type: partType, subOffset: subOffset, bytes: bytes)))
                        continue
                    case .spans:
                        break
                    }
                }
                values.append(value == .unknown ? "…" : renderValue(value, depth: 0))
            }
            return "(\(targets.joined(separator: ", "))) = (\(values.joined(separator: ", ")))"
        }

        /// Runtime helpers emitted as tail calls can express higher-level ivar
        /// operations more accurately than their low-level ABI argument list.
        func objcHelperStatement(callee: String, site: CallSite) -> String? {
            let args = site.arguments
            if callee.hasPrefix("objc_setProperty"), args.count >= 4,
               case .immediate(let rawOffset) = args[3],
               let offset = Int(exactly: rawOffset),
               let name = fieldName(at: offset, bytes: 1) {
                let value = renderValue(sanitizeValue(args[2]), depth: 0)
                let copied = callee.contains("copy") ? "[\(value) copy]" : value
                return "\(fieldPath(name)) = \(copied)"
            }
            if callee.hasPrefix("objc_storeStrong"), args.count >= 2,
               case .selfField(let offset) = args[0],
               case .immediate(0) = args[1],
               let name = fieldName(at: offset, bytes: 1) {
                return "\(fieldPath(name)) = nil"
            }
            return nil
        }

        let passthroughReturnHelpers = [
            "objc_autoreleaseReturnValue", "objc_retainAutoreleaseReturnValue",
            "objc_claimAutoreleasedReturnValue", "objc_retainAutoreleasedReturnValue",
        ]

        // The demangled result type, when it names a no-payload enum whose cases
        // this image publishes — so an immediate tag renders as `Type.case`.
        let returnTypeName: String? = Self.swiftReturnTypeName(of: function)
        let returnsNarrowInteger: Bool = returnTypeName.map {
            let type = TypeInference.classify($0)
            return type.category == .integer && [8, 16, 32].contains(type.width ?? 0)
        } ?? false

        func integerScalarAtomType(_ value: AbstractValue) -> ValueType? {
            if case .awaitResult(let ordinal) = value {
                guard let info = function.asyncFunclet, let parent = info.parent else { return nil }
                let resumes = info.chain.filter { address in
                    guard let origin = asyncIndex.funclets[address] else { return false }
                    return origin.parent == parent && origin.ordinal == ordinal && origin.kind == .awaitReturn
                }
                guard resumes.count == 1, let resume = resumes.first,
                      Self.awaitedResultRegister(into: resume, index: asyncIndex) == "x0",
                      let callee = asyncIndex.suspension(into: resume)?.1.calleeName,
                      let type = Self.swiftReturnTypeName(forDemangledName: callee)
                else { return nil }
                let classified = TypeInference.classify(type)
                return classified.category == .integer ? classified : nil
            }
            if case .argumentField(let argument, let offset) = value {
                // These atoms already denote an exact whole load or an
                // existing by-value entry seed. Partial class loads never
                // become argumentField atoms in the tracer.
                guard let map = argumentFieldMaps[argument] ?? classArgumentFieldMaps[argument],
                      let field = map.fields.first(where: { $0.offset == offset }),
                      (1...8).contains(field.bytes),
                      case .success(.whole(let name, let mangled)) = map.lookup(offset: offset, bytes: field.bytes)
                else { return nil }
                let type = map.fieldTypeNames[name] ?? (mangled == "Si" ? "Swift.Int" : mangled == "Su" ? "Swift.UInt" : "")
                let classified = TypeInference.classify(type)
                guard classified.category == .integer, classified.width == field.bytes * 8 else { return nil }
                return classified
            }
            if case .selfFieldValue(let offset) = value {
                guard let fieldMap else { return nil }
                let widths = selfFieldReadWidths[offset] ?? []
                let width: Int
                if widths.count == 1, let readWidth = widths.first {
                    width = readWidth
                } else if widths.isEmpty, case .swiftValueInstance(let seeds) = entry,
                          seeds.contains(where: { key, seed in
                              guard key.hasPrefix("x"), let register = Int(key.dropFirst()) else { return false }
                              return (0..<8).contains(register) && seed == value
                          }), let field = fieldMap.fields.first(where: { $0.offset == offset }) {
                    // The existing entry convention already supplied this exact
                    // scalar field; do not create a register or a field seed.
                    width = field.bytes
                } else {
                    return nil
                }
                guard (1...8).contains(width),
                      case .success(let hit) = fieldMap.lookup(offset: offset, bytes: width)
                else { return nil }
                let name: String, mangled: String, isPart: Bool
                switch hit {
                case .whole(let fieldName, let fieldType):
                    (name, mangled, isPart) = (fieldName, fieldType, false)
                case .part(let fieldName, let fieldType, _, _):
                    (name, mangled, isPart) = (fieldName, fieldType, true)
                case .spans: return nil
                }
                let type = fieldMap.fieldTypeNames[name] ?? (mangled == "Si" ? "Swift.Int" : mangled == "Su" ? "Swift.UInt" : "")
                let classified = TypeInference.classify(type)
                guard classified.category == .integer,
                      let field = fieldMap.fields.first(where: { $0.name == name && $0.offset <= offset && offset - $0.offset < $0.bytes }),
                      classified.width == field.bytes * 8
                else { return nil }
                // A partial integer-field read denotes the raw byte slice the
                // renderer names, not the whole containing integer. Only the
                // bytes actually read are available to a later conversion.
                return isPart ? .unsignedInteger(width * 8) : classified
            }
            // A C function's result has the width its declaration gives
            // it, when the call is bound to the library that declares it. A
            // function of this image with that name, or an import from
            // another provider, proves nothing; `long`, a pointer and an
            // enum have no narrow width, and a consumer's wish is no proof.
            if case .callResult(let site) = value, namedABISites.contains(site),
               let callee = calleeByAddress[site],
               let type = DisassembledFunction.cPrototype(of: callee)?.resultType {
                return TypeInference.classify(type)
            }
            guard case .callResult(let site) = value,
                  !multiWordResultSites.contains(site), !nonScalarObjCResultSites.contains(site),
                  let callee = calleeByAddress[site],
                  Self.callResultBank(of: callee, enumCaseIndex: enumCaseIndex,
                      classTypeIndex: classTypeIndex, fieldMaps: typeFieldMaps, cache: callResultBanks) == .integer,
                  let type = Self.swiftReturnTypeName(forDemangledName: callee)
            else { return nil }
            let classified = TypeInference.classify(type)
            return classified.category == .integer ? classified : nil
        }

        /// The function value a `blr` calls, when another call returned it:
        /// the register called is that call's first result word, the code,
        /// and x20 is its second, the context, and the call's signature
        /// returns a function. Either word alone, or the two from different
        /// calls, is no function value.
        func functionValueTarget(at insn: Instruction) -> AbstractValue? {
            guard insn.controlFlow == .call, insn.branchTarget == nil, calleeByAddress[insn.address] == nil,
                  case .callResult(let producer)? = analysis.indirectControlFlowTargets[insn.address],
                  multiWordResultSites.contains(producer),
                  sites[insn.address]?.x20Value == .callResultHigh(producer),
                  let callee = calleeByAddress[producer],
                  let type = DisassembledFunction.splitSignature(callee)?.result,
                  SwiftLowering.isThickFunctionValue(type)
            else { return nil }
            return .aggregate([.callResult(producer), .callResultHigh(producer)])
        }

        func typedReturnValue(_ rawValue: AbstractValue) -> AbstractValue {
            let value = sanitizeValue(rawValue)
            guard let returnTypeName else { return value }
            if returnsNarrowInteger {
                return Self.integerScalarValue(value, type: returnTypeName,
                    arguments: argumentTypes, atomType: integerScalarAtomType)
            }
            return Self.narrowedResult(Self.floatingPointValue(value, type: returnTypeName), type: returnTypeName)
        }

        /// Admit only whole-body self-load proofs. Offset-only trace atoms
        /// cannot identify their producers without this def-use evidence.
        func projectedSelfLoadReturn(_ value: AbstractValue, at address: UInt64, type: String) -> String? {
            guard function.objcMethod == nil, case .swiftInstance? = entry,
                  Self.isSwiftMangled(function.symbol),
                  let owner = Self.qualifiedSelfTypeFromDemangledName(function.demangledName),
                  let bank = functionReturnRegister, returnsDirectly,
                  type == "Swift.Int64" || type == "Swift.UInt64" || type == "Swift.Float",
                  (2...5).contains(function.instructions.count),
                  let load = function.instructions.first, load.address == function.startAddress,
                  let tail = function.instructions.last, tail.address == address,
                  tail.detail?.id == AARCH64_INS_RET, tail.controlFlow == .return,
                  let detail = load.detail, load.controlFlow == .sequential,
                  function.instructions.enumerated().allSatisfy({
                      $0.element.address == load.address + UInt64($0.offset * 4)
                  }),
                  !detail.writeback, !detail.postIndex, detail.operands.count == 2,
                  let destination = detail.operands[0].operand.register,
                  case .memory(let base, nil, let displacement) = detail.operands[1].operand,
                  base == PhysReg(kind: .gpr, number: 20, widthBits: 64),
                  let offset = Int(exactly: displacement), offset >= 0
            else { return nil }

            let signedBits = ValueTracer.signedLoadBits(detail)
            let zeroBits = ValueTracer.zeroExtendingSubwordLoadBits(detail)
            let isWordLoad = detail.id == AARCH64_INS_LDR
                && destination == PhysReg(kind: .gpr, number: 0, widthBits: 32)
            guard signedBits != nil || zeroBits != nil || isWordLoad else { return nil }

            // The admitted body does not save or restore a register. Its
            // load can only write a scratch GPR that preserves the caller's
            // reserved/preserved registers, self and link register.
            let link = PhysReg(kind: .gpr, number: 30, widthBits: 64)
            guard let ret = tail.detail,
                  ret.operands.isEmpty || (ret.operands.count == 1 && ret.operands[0].operand.register == link),
                  (0...17).contains(destination.number)
            else { return unknownRenderedValue() }

            func fieldAccess(_ instruction: Instruction, bytes: Int) -> Bool {
                guard let access = analysis.selfFieldAccesses[instruction.address] else { return false }
                return !access.isWrite && !access.isAddressOf && access.registerBytes == nil
                    && access.offset == offset && access.bytes == bytes
            }

            func primitive(_ mangled: String, name: String, in map: FieldMap) -> String {
                let printable = FieldMap.printableTypeName(mangled: mangled, resolved: map.fieldTypeNames[name])
                switch printable {
                case "Sf": return "Swift.Float"
                case "s4Int8V": return "Swift.Int8"
                case "s5Int16V": return "Swift.Int16"
                case "s5Int32V": return "Swift.Int32"
                case "s5UInt8V": return "Swift.UInt8"
                case "s6UInt16V": return "Swift.UInt16"
                case "s6UInt32V": return "Swift.UInt32"
                default: return printable
                }
            }

            let field = AbstractValue.selfFieldValue(offset: offset)
            let map = typeFieldMaps[owner].flatMap {
                $0.isStruct == true && $0.isGeneric == false && $0.trustLimitReason == nil ? $0 : nil
            }
            let instructions = function.instructions
            if instructions.count == 5, type == "Swift.UInt64", case .integer = bank,
               detail.id == AARCH64_INS_LDRB, destination.kind == .gpr, destination.widthBits == 32,
               destination.number != 0 {
                let w0 = PhysReg(kind: .gpr, number: 0, widthBits: 32)
                let x0 = PhysReg(kind: .gpr, number: 0, widthBits: 64)
                let xByte = PhysReg(kind: .gpr, number: destination.number, widthBits: 64)
                let wordLoad = instructions[1]
                let shift = instructions[2]
                let combine = instructions[3]
                guard let word = wordLoad.detail, wordLoad.controlFlow == .sequential,
                      word.id == AARCH64_INS_LDR, !word.writeback, !word.postIndex, word.operands.count == 2,
                      word.operands[0].operand.register == w0,
                      case .memory(let wordBase, nil, let wordOffset) = word.operands[1].operand,
                      wordBase == base, wordOffset == displacement,
                      let shiftDetail = shift.detail, shift.controlFlow == .sequential,
                      shiftDetail.id == AARCH64_INS_LSL, shiftDetail.operands.count == 3,
                      shiftDetail.operands.compactMap({ $0.operand.register }) == [xByte, xByte],
                      shiftDetail.operands[2].shiftedImmediate == 32,
                      let or = combine.detail, combine.controlFlow == .sequential,
                      or.id == AARCH64_INS_ORR, or.operands.count == 3,
                      or.operands.compactMap({ $0.operand.register }) == [x0, x0, xByte],
                      or.operands.allSatisfy({ $0.shift.type == AARCH64_SFT_INVALID
                          && $0.extender == AARCH64_EXT_INVALID })
                else { return nil }
                let low = AbstractValue.binary(.bitAnd, field, .immediate(0xffff_ffff))
                let byte = AbstractValue.binary(.bitAnd, field, .immediate(0xff))
                let high = AbstractValue.binary(.shiftLeft, byte, .immediate(32))
                guard let map, fieldAccess(load, bytes: 1), fieldAccess(wordLoad, bytes: 4),
                      case .success(.whole(let name, let mangled)) = map.lookup(offset: offset, bytes: 4),
                      primitive(mangled, name: name, in: map) == "Swift.UInt32",
                      case .success(.part(let byteName, let byteType, 0, 1)) = map.lookup(offset: offset, bytes: 1),
                      byteName == name, byteType == mangled,
                      value == .binary(.bitOr, low, high) || value == .binary(.bitOr, high, low)
                else { return unknownRenderedValue() }
                let path = fieldPath(name)
                return "(UInt64(\(path)) | (UInt64(UInt8(truncatingIfNeeded: \(path))) << 32))"
            }

            let middle = instructions.dropFirst().dropLast().filter {
                $0.detail?.id != AARCH64_INS_ALIAS_NOP || $0.detail?.operands.isEmpty != true
                    || $0.controlFlow != .sequential
            }
            let width: Int
            let rawField: AbstractValue
            if let signedBits {
                width = signedBits
                let shift = AbstractValue.immediate(UInt64(64 - signedBits))
                rawField = .binary(.arithmeticShiftRight, .binary(.shiftLeft, field, shift), shift)
            } else if let zeroBits {
                width = zeroBits
                rawField = .binary(.bitAnd, field, .immediate((UInt64(1) << zeroBits) - 1))
            } else if isWordLoad {
                width = 32
                rawField = .binary(.bitAnd, field, .immediate(0xffff_ffff))
            } else {
                return nil
            }

            let expected: AbstractValue
            switch (bank, type) {
            case (.integer, "Swift.Int64") where signedBits != nil && destination.widthBits == 64:
                guard middle.isEmpty, destination.number == 0 else { return nil }
                expected = rawField
            case (.integer, "Swift.UInt64") where destination.widthBits == 32:
                guard middle.isEmpty, destination.number == 0 else { return nil }
                expected = signedBits == nil ? rawField : .binary(.bitAnd, rawField, .immediate(0xffff_ffff))
            case (.floating, "Swift.Float"):
                guard signedBits != nil, middle.count == 1, let move = middle.first,
                      move.controlFlow == .sequential, let moveDetail = move.detail,
                      moveDetail.id == AARCH64_INS_FMOV, moveDetail.operands.count == 2,
                      moveDetail.operands[0].operand.register == PhysReg(kind: .vector, number: 0, widthBits: 32),
                      moveDetail.operands[1].operand.register == PhysReg(kind: .gpr, number: destination.number, widthBits: 32)
                else { return nil }
                // The exact low-view fold takes the sign extension away
                // for a word, but the byte and halfword still replicate.
                let bits = width == 32 ? field : rawField
                expected = .unary(.floatResult(bits: 32, upperZero: true), .unary(.floatFromBits(bits: 32), bits))
            default:
                return nil
            }
            guard let map, fieldAccess(load, bytes: width / 8),
                  case .success(.whole(let name, let mangled)) = map.lookup(offset: offset, bytes: width / 8)
            else { return signedBits == nil && zeroBits == nil ? nil : unknownRenderedValue() }

            let path = fieldPath(name)
            let storage = primitive(mangled, name: name, in: map)
            let signedStorage = storage == "Swift.Int\(width)"
            let unsignedStorage = storage == "Swift.UInt\(width)"
            let projected: String
            switch (type, storage, width) {
            case ("Swift.Int64", _, _) where signedStorage:
                projected = "Int64(\(path))"
            case ("Swift.Int64", _, _) where unsignedStorage:
                projected = "Int64(Int\(width)(bitPattern: \(path)))"
            case ("Swift.Int64", "Swift.Float", 32):
                projected = "Int64(Int32(bitPattern: \(path).bitPattern))"
            case ("Swift.UInt64", "Swift.Float", 32) where signedBits == nil && zeroBits == nil:
                projected = "UInt64(\(path).bitPattern)"
            case ("Swift.UInt64", _, _) where unsignedStorage && zeroBits != nil:
                projected = "UInt64(\(path))"
            case ("Swift.UInt64", _, _) where signedStorage && signedBits != nil:
                projected = "UInt64(UInt32(bitPattern: Int32(\(path))))"
            case ("Swift.Float", _, _) where signedStorage && width < 32:
                projected = "Float(bitPattern: UInt32(bitPattern: Int32(\(path))))"
            case ("Swift.Float", "Swift.Float", 32):
                projected = path
            default:
                return signedBits == nil && zeroBits == nil ? nil : unknownRenderedValue()
            }
            // An entry seed, different leaf or later rewrite cannot stand in
            // for this load. Only spell the independently matched trace.
            return value == expected ? projected : unknownRenderedValue()
        }

        func renderReturnValue(_ rawValue: AbstractValue, before address: UInt64) -> String {
            let initialUnknowns = unknownRenderCount
            defer {
                if trackReturnRendering { completeReturnRendering[address] = unknownRenderCount == initialUnknowns }
            }
            let value = sanitizeValue(rawValue)
            if let returnTypeName,
               let projected = projectedSelfLoadReturn(value, at: address, type: returnTypeName) {
                return projected
            }
            // An immediate returned from an enum-typed function is that enum's
            // case tag: name it (`return Color.green`) instead of printing the
            // raw discriminant. Declines — leaving the integer — for payload
            // enums, unknown/ambiguous enums, and out-of-range tags.
            if case .immediate(let tag) = value, let returnTypeName,
               tag <= UInt64(Int.max),
               let caseName = enumCaseIndex.caseName(ofEnum: returnTypeName, tag: Int(tag)) {
                return "\(returnTypeName).\(caseName)"
            }
            // A payload enum returned as a constant empty case: unlike a no-payload
            // enum, the discriminant is NOT this single register — x0 holds the
            // payload and the tag lives in x1 for a two-register direct return. The
            // tracer already captured x1 at the `ret` (as `exitYieldValues`), so
            // hand both to `PayloadEnumCaseIndex`, which names the case ONLY on an
            // exact byte-pattern match against the statically-resolved encoding and
            // declines otherwise — leaving the raw integer this method falls through
            // to. That decline is the important half: it is why a payload case, an
            // extra-inhabitant-encoded case, or an unknown enum never gets a name.
            if case .immediate(let x0) = value, let returnTypeName {
                let x1: UInt64? = {
                    guard case .immediate(let value)? = analysis.exitYieldValues[address].map(sanitizeValue)
                    else { return nil }
                    return value
                }()
                if let caseName = payloadEnumIndex.caseName(ofEnum: returnTypeName, x0: x0, x1: x1) {
                    return "\(returnTypeName).\(caseName)"
                }
            }
            // A constant returned from a Bool- or floating-point-typed function
            // reads per its type: `true`/`false`, or the float decimal instead of
            // the raw IEEE-754 bit pattern.
            if case .immediate(let bits) = value, let returnTypeName,
               let typed = Self.renderTypedConstant(bits: bits, type: returnTypeName) {
                return typed
            }
            // If this exact expression was just stored to a known ivar, return
            // the ivar's new value. This turns load/add/store/mov/ret into the
            // source-like `_count += delta; return _count` form.
            let matchingStore = analysis.selfFieldAccesses
                .filter { candidate, access in
                    candidate < address && access.isWrite
                        && access.storedValue.map(sanitizeValue) == value
                }
                .max(by: { $0.key < $1.key })?.value
            let projected = returnsNarrowInteger ? typedReturnValue(value) : value
            if let matchingStore, (!returnsNarrowInteger || projected == value),
               let name = fieldName(at: matchingStore.offset, bytes: matchingStore.bytes) {
                return fieldPath(name)
            }
            if returnTypeName != nil {
                return renderValue(returnsNarrowInteger ? projected : typedReturnValue(value), depth: 0)
            }
            return renderValue(value, depth: 0)
        }

        // The return type's complete stored-property layout, when it is a struct
        // this image lays out in full: what an x8-indirect return is checked
        // against field by field.
        let returnLayout: FieldMap? = returnTypeName.flatMap {
            Self.completeValueLayout(of: $0, fieldMaps: typeFieldMaps, classTypeIndex: classTypeIndex)
        }

        func floatingFieldValue(_ value: AbstractValue, mangledType: String) -> AbstractValue? {
            guard case .select = value else { return nil }
            let code = objcFieldSyntax ? String(mangledType.drop(while: { "rnNoORVA".contains($0) })) : mangledType
            let type: String
            switch code {
            case "Sd", "d", "D": type = "Swift.Double"
            case "Sf", "f": type = "Swift.Float"
            case "s7Float16V": type = "Swift.Float16"
            default: return nil
            }
            return Self.floatingPointValue(value, type: type)
        }

        /// A stored field's value, read per the field's own type: a `Bool` or
        /// floating-point constant as its literal, anything else as the value.
        func renderFieldValue(_ value: AbstractValue, mangledType: String) -> String {
            let typeName: String? = switch mangledType {
            case "Sb": "Swift.Bool"
            case "Sd": "Swift.Double"
            case "Sf": "Swift.Float"
            // A half's constant is its own 16-bit pattern (`fmov h1, #1.5`
            // carries 0x3e00), which is no integer the field holds. Its field
            // record is a symbolic reference, so the name is the resolved one.
            case "s7Float16V", "Swift.Float16": "Swift.Float16"
            default: nil
            }
            if case .immediate(let bits) = value, let typeName,
               let typed = Self.renderTypedConstant(bits: bits, type: typeName) {
                return typed
            }
            return renderValue(floatingFieldValue(value, mangledType: mangledType) ?? value, depth: 0)
        }

        /// The call whose indirect result the stores are, verbatim: every store is
        /// the word at its own offset of ONE call's result, in order, covering
        /// that result's whole size. The shape a `-Onone` body produces when it
        /// calls an initializer into a temporary and then copies the temporary
        /// into its own result buffer.
        func wholeCallResult(from stores: [Int: IndirectResultExit.Store]) -> UInt64? {
            var site: UInt64?
            for (offset, store) in stores {
                guard store.bytes == 8, case .indirectCallResultWord(let s, let wordOffset) = store.value,
                      wordOffset == offset, site == nil || site == s
                else { return nil }
                site = s
            }
            guard let site, case .indirect(let size?)? = calleeConventions[site],
                  stores.count == size / 8, stores.keys.allSatisfy({ $0 % 8 == 0 && $0 < size })
            else { return nil }
            return site
        }

        /// The rendered return of an x8-indirect function at this `ret`, with the
        /// values it embeds (so the calls they came from are consumed), or nil
        /// when nothing about the buffer is provable there.
        func indirectReturn(at address: UInt64) -> (rendered: String, consumedValues: [AbstractValue])? {
            guard let exit = analysis.exitIndirectResults[address], !exit.poisoned else { return nil }
            // The whole buffer is one callee's result: `return callee(args)`.
            let wholeSite: UInt64? = exit.whole != nil && exit.stores.isEmpty
                ? exit.whole : wholeCallResult(from: exit.stores)
            if let wholeSite {
                let value = AbstractValue.callResult(wholeSite)
                let rendered = renderValue(value, depth: 0)
                guard rendered != "?", !rendered.hasPrefix("/* unresolved") else { return nil }
                return (rendered, [value])
            }
            guard exit.whole == nil, let returnTypeName else { return nil }
            // A payload enum: the tag bytes name the case (exactly, or not at
            // all), and a payload case's words come from its declared type.
            if returnLayout == nil {
                var observed: [Int: (bytes: Int, immediate: UInt64?)] = [:]
                for (offset, store) in exit.stores {
                    let value = sanitizeValue(store.value)
                    if case .immediate(let bits) = value {
                        observed[offset] = (store.bytes, bits)
                    } else {
                        observed[offset] = (store.bytes, nil)
                    }
                }
                guard let enumCase = payloadEnumIndex.indirectCase(ofEnum: returnTypeName, stores: observed)
                else { return nil }
                if enumCase.payloadWordOffsets.isEmpty {
                    return ("\(returnTypeName).\(enumCase.name)", [])
                }
                let values = enumCase.payloadWordOffsets.compactMap { exit.stores[$0]?.value }.map(sanitizeValue)
                guard values.count == enumCase.payloadWordOffsets.count else { return nil }
                let rendered = values.map { renderValue($0, depth: 0) }
                guard rendered.contains(where: { $0 != "?" }) else { return nil }
                return ("\(returnTypeName).\(enumCase.name)(\(rendered.joined(separator: ", ")))", values)
            }
            guard let layout = returnLayout else { return nil }
            // Every store must land exactly on a field, and every field must be
            // stored: a partial set is declined, never padded.
            let fields = layout.fields
            for (offset, store) in exit.stores {
                guard fields.contains(where: { $0.offset == offset && $0.bytes == store.bytes }) else { return nil }
            }
            var parts: [String] = []
            var values: [AbstractValue] = []
            var known = 0
            for field in fields {
                guard let store = exit.stores[field.offset], store.bytes == field.bytes else { return nil }
                let value = sanitizeValue(store.value)
                let text = renderFieldValue(value, mangledType: FieldMap.printableTypeName(
                    mangled: field.typeMangledName, resolved: layout.fieldTypeNames[field.name]))
                if text != "?" { known += 1 }
                parts.append("\(field.name): \(text)")
                values.append(value)
            }
            // Stores whose values are all unknown say nothing a bare `return ?`
            // does not; the field-wise form is kept for where it adds a value.
            guard known > 0 else { return nil }
            return ("\(returnTypeName)(\(parts.joined(separator: ", ")))", values)
        }

        /// The two words of the String a Swift function returns at this
        /// `ret`, x0 and x1. A String is never read from x0 alone.
        func swiftStringReturnWords(at address: UInt64) -> (low: AbstractValue, high: AbstractValue)? {
            guard returnTypeName == "Swift.String",
                  let low = analysis.exitValues[address].map(sanitizeValue),
                  // Alone, a String call's second word sanitizes to unknown;
                  // here it is read beside its first.
                  let high = analysis.exitYieldValues[address].map({ value in
                      if case .callResultHigh = value { return value }
                      return sanitizeValue(value)
                  })
            else { return nil }
            return (low, high)
        }

        /// The call whose whole String result a Swift function returns at
        /// this `ret`. A call whose result is some other two-word type (a
        /// struct holding a String) has the same bits, but is not the String.
        func swiftStringReturnCall(at address: UInt64) -> UInt64? {
            guard let (low, high) = swiftStringReturnWords(at: address),
                  let site = stringCallResult(low, high),
                  calleeByAddress[site].flatMap({ Self.swiftReturnTypeName(forDemangledName: $0) }) == "Swift.String"
            else { return nil }
            return site
        }

        /// Whether the body stores outside its own frame. A call needs no
        /// check: the tracer forgets a value read from memory across one.
        func writesMemory() -> Bool {
            function.instructions.contains { insn in
                (insn.controlFlow ?? .sequential) == .sequential && Self.isOrderingEffect(insn)
            }
        }

        /// The literal a String's two words spell, or the pick between two
        /// of them: x0 and x1 both selects on one condition, as a ternary
        /// lowers to a `csel` per word over the same flags. Each arm pairs
        /// the two words its own side selects. Selects on two conditions
        /// (two flag setters, or `ne` and `eq` of one) pick words that need
        /// not belong to one String, and are no pick. Two equal conditions
        /// that read memory are one condition only where nothing can write
        /// it: `self.flag != 0` before and after `*p = 1` spell the same
        /// and may differ.
        func swiftStringPick(_ low: AbstractValue, _ high: AbstractValue, depth: Int) -> String? {
            if let literal = swiftStringLiteral(low, high) { return literal }
            guard depth < 6,
                  case .select(let condition, let lowTrue, let lowFalse) = low,
                  case .select(condition, let highTrue, let highFalse) = high,
                  !Self.readsMemory(condition) || !writesMemory(),
                  let whenTrue = swiftStringPick(lowTrue, highTrue, depth: depth + 1),
                  let whenFalse = swiftStringPick(lowFalse, highFalse, depth: depth + 1)
            else { return nil }
            return "(\(renderValue(condition, depth: 0)) ? \(whenTrue) : \(whenFalse))"
        }

        /// The String a Swift function returns at this `ret`, read from both
        /// of its words: a literal they spell or a pick between literals,
        /// the whole result of a call that itself returns a String, or one
        /// String field of self. With the call it consumes, if any.
        func swiftStringReturn(at address: UInt64) -> (rendered: String, consumedSite: UInt64?)? {
            guard let (low, high) = swiftStringReturnWords(at: address) else { return nil }
            if let literal = swiftStringPick(low, high, depth: 0) { return (literal, nil) }
            if let site = swiftStringReturnCall(at: address) {
                let rendered = renderValue(.callResult(site), depth: 0)
                guard rendered != "?", !rendered.hasPrefix("/* unresolved") else { return nil }
                return (rendered, site)
            }
            if case .selfFieldValue(let offset) = low, high == .selfFieldValue(offset: offset + 8),
               case .success(.whole(let name, "SS"))? = fieldMap?.lookup(offset: offset, bytes: 16) {
                return (fieldPath(name), nil)
            }
            return nil
        }

        func collectCallResults(in value: AbstractValue, into consumed: inout Set<UInt64>) {
            switch value {
            case .callResult(let address) where adoptedObjCSuperResults.contains(address):
                break
            case .callResult(let address) where multiWordResultSites.contains(address) || nonScalarObjCResultSites.contains(address):
                // One part of a multi-word result renders `?`, so the call
                // still needs its own statement.
                break
            case .aggregate(let words) where words.count == 2:
                if case .callResult(let site) = words[0], words[1] == .callResultHigh(site),
                   multiWordResultSites.contains(site) {
                    consumed.insert(site)
                } else {
                    for word in words { collectCallResults(in: word, into: &consumed) }
                }
            case .callResult(let address), .indirectCallResultWord(let address, _):
                consumed.insert(address)
            case .arrayLiteral(let site, _):
                // The `_allocateUninitializedArray` at `site` is folded into the
                // literal, so drop its standalone `[…]` statement.
                consumed.insert(site)
            case .binary(_, let lhs, let rhs):
                collectCallResults(in: lhs, into: &consumed)
                collectCallResults(in: rhs, into: &consumed)
            case .unary(_, let operand):
                collectCallResults(in: operand, into: &consumed)
            case .select(let condition, let whenTrue, let whenFalse):
                collectCallResults(in: condition, into: &consumed)
                collectCallResults(in: whenTrue, into: &consumed)
                collectCallResults(in: whenFalse, into: &consumed)
            case .aggregate(let values):
                for value in values { collectCallResults(in: value, into: &consumed) }
            default:
                break
            }
        }

        // The `ret`s of a throwing function that throw. Swift returns the error
        // in x21 and the caller tests it; a normal exit leaves x21 as it came in,
        // which the tracer never knows. So an exit throws only where x21 is
        // proven set: a non-zero constant (typed throws sets `w21 = 1`) or a
        // fresh `swift_allocError` box (untyped). A merged exit
        // (`csel x21, x21, x8, eq`) proves neither, and keeps its `return`.
        // Rendered as a return, a throw exit printed its x0 as the result: the
        // typed error's payload (`return 0` for `.bad`), or a dead call's.
        let throwsSignature = function.objcMethod == nil
            ? function.analysisName.flatMap(DisassembledFunction.splitSignature).map { signature in
                // A specialization that binds the thrown type to `Swift.Never`
                // cannot throw: its exits are plain returns.
                var signature = signature
                if signature.isThrowing && function.specializationBindsThrownTypeToNever {
                    signature.isThrowing = false
                    signature.thrownType = nil
                }
                return signature
            } : nil
        let typedErrorX0IsInactive = throwsSignature?.thrownType != nil
            && Self.hasIndirectFiveWordTypedThrowResult(function, fieldMaps: typeFieldMaps)
        // The positive half: x0 is the error only where the direct schema
        // is proven. The veto above stays as a second, independent refusal.
        let typedErrorIsInX0 = throwsSignature?.thrownType != nil
            && Self.provesDirectTypedErrorCarrier(
                function, fieldMaps: typeFieldMaps, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex)
        // An async throwing function returns through its context's
        // ResumeParent with the error in x20, zero for none: `swift_allocError`
        // then `mov x20, x0; br x0` throws, `mov x20, #0; br x1` returns. A
        // rethrow passes on the error an await-return funclet received in x20:
        // the exit is reached only through the non-zero edge of `cbz`/`cbnz
        // x20` with nothing writing x20 since. Both rendered as a bare
        // `return` (`if (x20 == 0) { return (awaited1 << 1) } else { return }`).
        let opaqueErrorProofTransfer = originalIndirectExitTransfers.contains { !asyncReturns.contains($0) }
        /// A call to the runtime's own `swift_allocError`: that exact name,
        /// bound to the library's function. Its result is a fresh error
        /// box, never null. A prefix admitted any function spelled
        /// `swift_allocError…`: one that returns null, copied to x21 before
        /// a normal return, rendered `throw ?`.
        func allocatesErrorBox(at site: UInt64) -> Bool {
            guard let insn = function.instructions.first(where: { $0.address == site }) else { return false }
            return DisassembledFunction.calleeName(of: insn) == "swift_allocError" && insn.facts.namedABIContract
        }
        /// The runtime's throw hooks, by their exact names. The provider
        /// table does not list `swift_willThrow`, so no binding is asked.
        let willThrowHooks: Set<String> = ["swift_willThrow", "swift_willThrowTyped", "swift_willThrowTypedImpl"]
        let asyncThrowExits: Set<UInt64> = {
            guard throwsSignature?.isThrowing == true, !asyncReturns.isEmpty else { return [] }
            var exits = Set<UInt64>()
            let blocks = cfg.basicBlocks(of: function, consumer: "async-throw-exits")
            let blockOf = Dictionary(blocks.flatMap { block in block.instructions.map { ($0.address, block) } },
                                     uniquingKeysWith: { a, _ in a })
            var predecessors: [UInt64: [BasicBlock]] = [:]
            for block in blocks { for successor in Set(block.successors) { predecessors[successor, default: []].append(block) } }
            // x20 is callee-saved: a call keeps it unless the callee's own body
            // proves otherwise (an outlined fragment, `calleeClobbers`).
            // Counting every call as a write turned a rethrow after a cleanup
            // `bl swift_release` into `return`, though the binary tests x20
            // right after such calls itself.
            func writesX20(_ insn: Instruction) -> Bool {
                if insn.controlFlow == .call {
                    return tracer.clobbers(atCall: insn).contains("x20")
                }
                return insn.detail?.writtenRegisterKeys.contains("x20") != false
            }
            /// Whether every path into `block` (up to `address`) leaves the
            /// non-zero edge of a test of x20 with x20 untouched since.
            func guardedNonZero(_ block: BasicBlock, before address: UInt64, depth: Int) -> Bool {
                guard depth < 8 else { return false }
                if block.instructions.contains(where: { $0.address < address && writesX20($0) }) { return false }
                guard let into = predecessors[block.startAddress], into.count == 1, let previous = into.first,
                      let test = previous.instructions.last, let detail = test.detail
                else { return false }
                if detail.id == AARCH64_INS_CBZ || detail.id == AARCH64_INS_CBNZ,
                   detail.operands.first?.operand.register?.key == "x20",
                   detail.operands.first?.operand.register?.widthBits == 64 {
                    let taken = test.branchTarget == block.startAddress
                    let nonZero = detail.id == AARCH64_INS_CBNZ ? taken : !taken
                    if previous.successors.count == 2 && Set(previous.successors).count == 2 { return nonZero }
                    return false
                }
                // An unconditional or fall-through hop: keep walking back.
                guard test.controlFlow != .conditionalBranch, !writesX20(test) else { return false }
                return guardedNonZero(previous, before: UInt64.max, depth: depth + 1)
            }
            for address in asyncReturns {
                switch analysis.exitAsyncErrorValues[address] {
                case .immediate(let value)?:
                    if value != 0 { exits.insert(address) }
                case .callResult(let site)?:
                    if allocatesErrorBox(at: site) { exits.insert(address) }
                default:
                    if let block = blockOf[address], guardedNonZero(block, before: address, depth: 0) {
                        exits.insert(address)
                    }
                }
            }
            return exits
        }()
        // What `swift_willThrow` was called with, in x21. It is called only
        // with an error about to be thrown, never null
        // (swift/lib/SILGen/SILGenStmt.cpp, emitThrow), so an exit whose
        // x21 is one of these returns that error: by the convention a
        // non-zero x21 at return is a throw. `throw e` of an error
        // parameter is `mov x21, x0; bl swift_willThrow; …; ret`, and was
        // left an unresolved exit, as was any error not from
        // `swift_allocError`.
        let willThrowErrors: [(site: UInt64, value: AbstractValue)] = function.instructions.compactMap { insn in
            // An in-image function of the hook's name may be called with
            // anything in x21, null included: `mov x21, x1; bl
            // swift_willThrow; mov x0, #8; ret` around one rendered
            // `throw arg1`, and returns 8 when arg1 is zero. So a hook is
            // evidence only when the call leaves the image. That also
            // declines a `swift_willThrowTyped` the compiler emitted into
            // this image; no fixture's render rests on one (seven typed
            // images rendered the same with and without it).
            guard insn.controlFlow == .call,
                  let callee = DisassembledFunction.calleeName(of: insn), willThrowHooks.contains(callee),
                  callTargets[insn.address] == nil,
                  let error = analysis.callSites[insn.address]?.errorValue
            else { return nil }
            return (insn.address, error)
        }
        // The hook proves its value an error only where the hook ran. On a
        // path that does not pass it, the same value in x21 is whatever it
        // is, null included: `b ? { x21 = e; swift_willThrow() } : { x21 =
        // e }` rendered `throw arg1` on both arms.
        let hookBlocks = willThrowErrors.isEmpty ? [] : cfg.basicBlocks(of: function, consumer: "throw-hook-dominance")
        /// Whether every path from the entry to `address` runs the hook
        /// call at `site`: in the same block before it, or in a block
        /// without which `address` cannot be reached.
        func hookDominates(_ site: UInt64, _ address: UInt64) -> Bool {
            func block(of address: UInt64) -> BasicBlock? {
                hookBlocks.first { $0.instructions.contains { $0.address == address } }
            }
            guard let entry = hookBlocks.first, let hook = block(of: site), let target = block(of: address)
            else { return false }
            if hook.startAddress == target.startAddress { return site < address }
            let byStart = Dictionary(hookBlocks.map { ($0.startAddress, $0) }, uniquingKeysWith: { a, _ in a })
            var seen: Set<UInt64> = [hook.startAddress]
            var work = [entry.startAddress]
            while let start = work.popLast() {
                guard seen.insert(start).inserted, let next = byStart[start] else { continue }
                if start == target.startAddress { return false }
                work.append(contentsOf: next.successors)
            }
            return true
        }
        func isErrorBox(_ value: AbstractValue) -> Bool {
            guard case .callResult(let site) = value else { return false }
            return allocatesErrorBox(at: site)
        }
        /// Whether x21 at an exit is a proven thrown error: a non-zero flag
        /// (typed throws), a fresh `swift_allocError` box, or the error
        /// `swift_willThrow` was called with. Two unknowns are not the same
        /// value: a `ret` shared by a rethrow and a normal return has
        /// neither known.
        func isThrownError(_ value: AbstractValue, at address: UInt64) -> Bool {
            if value != .unknown,
               willThrowErrors.contains(where: { $0.value == value && hookDominates($0.site, address) }) { return true }
            switch value {
            case .immediate(let flag): return flag != 0
            case .callResult(let site):
                return allocatesErrorBox(at: site)
            default: return false
            }
        }
        // x21 is callee-saved: a call keeps it unless the callee may throw or
        // its own body does not restore it (an outlined fragment).
        func callPreservesX21(_ call: Instruction) -> Bool {
            if tracer.clobbers(atCall: call).contains("x21") { return false }
            return ValueTracer.provablyDoesNotThrow(call)
        }
        // An error no hook announced: a rethrow tests x21 after a throwing
        // call and leaves with it as it is. Where x21 is proven nonzero
        // (`SwiftErrorExitProof.errorPoints`) the exit is a throw, though
        // of a value nothing names yet.
        let provenErrors: (points: Set<UInt64>, edges: Set<CFGEdge>) = {
            guard let signature = throwsSignature, signature.isThrowing, !signature.isAsync, !opaqueErrorProofTransfer
            else { return ([], []) }
            return SwiftErrorExitProof.errorPoints(
                blocks: cfg.basicBlocks(of: function, consumer: "error-edge-proof"), entry: function.startAddress,
                key: "x21", callPreserves: callPreservesX21)
        }()
        /// Whether the path that enters `exit`'s block from the block
        /// ending at `end` arrives at `exit` with x21 a proven error.
        /// A block that goes nowhere else has the throw printed at its
        /// end. The error edge of the test itself (`cbnz x21, epilogue`,
        /// swiftc's usual layout) has no block of its own: a throw at the
        /// end of the test block read as unconditional, so that edge is
        /// reported apart (`conditional`) and printed as an edge.
        func errorReaches(_ exit: UInt64, from end: UInt64, conditional: Bool = false) -> Bool {
            guard !provenErrors.edges.isEmpty else { return false }
            let blocks = cfg.basicBlocks(of: function, consumer: "error-edge-proof")
            guard let block = blocks.first(where: { $0.instructions.contains { $0.address == exit } }),
                  provenErrors.edges.contains(CFGEdge(from: end, to: block.startAddress)),
                  let from = blocks.first(where: { $0.instructions.last?.address == end }),
                  conditional ? DisassembledFunction.isTwoWayTest(from)
                              : Set(from.successors) == [block.startAddress]
            else { return false }
            return block.instructions.prefix(while: { $0.address != exit }).allSatisfy { insn in
                if insn.controlFlow == .call { return callPreservesX21(insn) }
                return insn.detail.map { !$0.writtenRegisterKeys.contains("x21") } ?? false
            }
        }
        // A throw that falls into the normal epilogue shares its `ret` with
        // the return: `if (r0 < 0) { swift_willThrow(…) }; return r0` for a
        // function that throws on that path. Per path into the `ret`, a proven
        // error makes that path end in a throw, at the end of its predecessor
        // block; when every path throws, the `ret` itself does.
        var mergedThrowEnds = Set<UInt64>()
        // x0 at the shared `ret` along each of those paths: the typed error
        // it throws, where x0 carries one. The shared block may be what
        // writes it (`mov w21, #1; b tail` … `tail: mov w0, #1; ret`, the
        // tag and a returned nothing folded into one instruction).
        var mergedThrowValues: [UInt64: AbstractValue] = [:]
        var mergedThrowExits = Set<UInt64>()
        // A test's own error edge into an exit other paths share: the test
        // instruction, and the block that edge enters.
        var errorEdgeThrows: [UInt64: UInt64] = [:]
        if throwsSignature?.isThrowing == true && !opaqueErrorProofTransfer {
            let sharedExitBlocks = cfg.basicBlocks(of: function, consumer: "merged-throw-epilogue")
            /// Whether the block a throwing path shares with the return does
            /// nothing a reader sees before its `ret`. The throw is printed
            /// at the end of the throwing path, ahead of that block, so work
            /// in the block read as skipped by the throw: `defer {
            /// log.entries = 99 }; if x == 3 { throw … }` rendered `throw ?`
            /// and only then `arg0.entries = 99`, under a plain `return`.
            /// A store and a call that is not runtime noise are such work.
            /// An exit that is not found shares nothing provable.
            func sharedBlockIsEpilogueOnly(before exit: UInt64) -> Bool {
                guard let block = sharedExitBlocks.first(where: { $0.instructions.contains { $0.address == exit } })
                else { return false }
                for insn in block.instructions.prefix(while: { $0.address != exit }) {
                    if insn.controlFlow == .call, !DisassembledFunction.isRuntimeNoise(insn) { return false }
                    // Every store mnemonic (`str`, `stp`, `stur`, `strb`,
                    // `st1`, …): none is part of an epilogue, which loads.
                    if insn.text.hasPrefix("st") { return false }
                }
                return true
            }
            for (exit, paths) in analysis.exitErrorValuesByPredecessor {
                let onEdge = Set(paths.keys.filter { errorReaches(exit, from: $0, conditional: true) })
                let throwing = paths.filter {
                    isThrownError($0.value, at: $0.key) || errorReaches(exit, from: $0.key) || onEdge.contains($0.key)
                }.map(\.key)
                guard !throwing.isEmpty else { continue }
                if throwing.count == paths.count {
                    mergedThrowExits.insert(exit)
                } else if !sharedBlockIsEpilogueOnly(before: exit) {
                    // Neither a throw before the shared work nor a return
                    // after it is true of every path: the exit stays
                    // unresolved.
                    continue
                } else {
                    mergedThrowEnds.formUnion(throwing.filter { !onEdge.contains($0) })
                    for end in throwing where !onEdge.contains(end) {
                        let value = analysis.exitValuesByPredecessor[exit]?[end] ?? .unknown
                        // One path end, one value: two exits that disagree
                        // leave it unknown.
                        mergedThrowValues[end] = mergedThrowValues[end].map { $0 == value ? value : .unknown } ?? value
                    }
                    if let target = sharedExitBlocks.first(where: { $0.instructions.contains { $0.address == exit } })?.startAddress {
                        for end in onEdge { errorEdgeThrows[end] = target }
                    }
                    // The value returned is the normal paths' alone: the
                    // throwing one's x0 is what `swift_willThrow` left, and
                    // joined in, `plainThrow` read `return ((arg0 < 0) ? r1
                    // : …)`. Paths that disagree leave it unknown.
                    func normalValue(_ byPath: [UInt64: AbstractValue]?) -> AbstractValue {
                        let normal = (byPath ?? [:]).filter { !throwing.contains($0.key) }.map(\.value)
                        guard let first = normal.first, normal.allSatisfy({ $0 == first }) else { return .unknown }
                        return first
                    }
                    analysis.exitValues[exit] = normalValue(analysis.exitValuesByPredecessor[exit])
                    analysis.exitFloatValues[exit] = normalValue(analysis.exitFloatValuesByPredecessor[exit])
                }
            }
        }
        let throwExits: Set<UInt64> = {
            guard throwsSignature?.isThrowing == true, !opaqueErrorProofTransfer else { return [] }
            // An exit only the error edge reaches has no x21 value to look
            // up: the tracer knows nothing of what the callee left there.
            let edgeProven = function.instructions.filter {
                $0.controlFlow == .return && provenErrors.points.contains($0.address)
            }.map(\.address)
            return asyncThrowExits.union(mergedThrowExits).union(edgeProven).union(analysis.exitErrorValues.compactMap { address, value in
                isThrownError(value, at: address) ? address : nil
            })
        }()

        // Which exits are proven normal (`SwiftErrorExitProof`). x21 arrives
        // as the caller's armed zero in a synchronous function, so a path that
        // never writes it has not thrown; an async function's x20 arrives
        // holding self and proves nothing. Paths a merged throw already ends
        // are not asked to be normal.
        let errorProofBlocks = throwsSignature?.isThrowing == true && !opaqueErrorProofTransfer
            ? cfg.basicBlocks(of: function, consumer: "error-proof") : []
        let mergedThrowEdges: Set<CFGEdge> = {
            guard !errorProofBlocks.isEmpty else { return [] }
            let blockStart = Dictionary(errorProofBlocks.flatMap { block in
                block.instructions.map { ($0.address, block.startAddress) }
            }, uniquingKeysWith: { a, _ in a })
            var edges = Set<CFGEdge>()
            for (exit, paths) in analysis.exitErrorValuesByPredecessor {
                guard let to = blockStart[exit] else { continue }
                for end in paths.keys where mergedThrowEnds.contains(end) || errorEdgeThrows[end] == to {
                    edges.insert(CFGEdge(from: end, to: to))
                }
            }
            return edges
        }()
        let syncNoErrorPoints = errorProofBlocks.isEmpty ? [] : SwiftErrorExitProof.noErrorPoints(
            blocks: errorProofBlocks, entry: function.startAddress, key: "x21",
            entryIsNoError: throwsSignature?.isAsync != true, excluding: mergedThrowEdges,
            // A copy of x21 parked in a callee-saved register is the same
            // value after a call that keeps that register.
            copySurvives: { call, register in
                Self.calleeSavedCopyRegisters.contains(register) && !tracer.clobbers(atCall: call).contains(register)
            },
            callPreserves: callPreservesX21
        )
        // -Onone spills the incoming x21 and reloads it on the way out. The
        // saved-register proof follows that through the frame; it holds only
        // where every path hands the entry value back.
        let entryX21Exits: Set<UInt64> = {
            guard !errorProofBlocks.isEmpty, throwsSignature?.isAsync != true,
                  let exits = Preservation.entryValuesAtExits(
                      blocks: errorProofBlocks, entry: function.startAddress,
                      addresses: Set(function.instructions.map(\.address)), excluding: mergedThrowEdges,
                      callEffect: { call in
                          var clobbered = tracer.clobbers(atCall: call)
                          if !callPreservesX21(call) { clobbered.insert("x21") }
                          return CalleeEffect(clobbers: clobbered)
                      })
            else { return [] }
            // The saved-register proof follows only paths from the entry; an
            // exit some other way reaches is not covered by it.
            let modelled = SwiftErrorExitProof.modelledBlocks(blocks: errorProofBlocks, entry: function.startAddress)
            let blockOf = Dictionary(errorProofBlocks.flatMap { block in
                block.instructions.map { ($0.address, block.startAddress) }
            }, uniquingKeysWith: { a, _ in a })
            return Set(exits.filter { exit, preserved in
                preserved.contains("x21") && blockOf[exit].map(modelled.contains) == true
            }.keys)
        }()
        let asyncNoErrorPoints = errorProofBlocks.isEmpty || asyncReturns.isEmpty ? [] : SwiftErrorExitProof.noErrorPoints(
            blocks: errorProofBlocks, entry: function.startAddress, key: "x20", entryIsNoError: false
        ) { call in
            !tracer.clobbers(atCall: call).contains("x20")
        }

        func normalReturnIsProven(at address: UInt64) -> Bool {
            guard throwsSignature?.isThrowing == true else { return true }
            if opaqueErrorProofTransfer { return false }
            if asyncReturns.contains(address) {
                return analysis.exitAsyncErrorValues[address] == .immediate(0) || asyncNoErrorPoints.contains(address)
            }
            if analysis.exitErrorValues[address] == .immediate(0) { return true }
            if let paths = analysis.exitErrorValuesByPredecessor[address], !paths.isEmpty,
               paths.values.allSatisfy({ $0 == .immediate(0) }) { return true }
            return syncNoErrorPoints.contains(address) || entryX21Exits.contains(address)
        }

        // A synchronous throwing function whose `ret` ends a block that
        // ends in a throwing call, with nothing after the call writing x21,
        // and x21 proven zero going into the call: the callee leaves x21 as
        // its error, or as the zero it was handed, so the exit throws
        // exactly when the callee threw. It is neither a proven return nor
        // a throw but the callee's outcome handed on (`return try …`).
        // Without the zero into the call, a callee's success could leave a
        // stale x21 the caller reads as an error.
        let throwingForwardCalls: [UInt64: UInt64] = {
            guard let signature = throwsSignature, signature.isThrowing, !signature.isAsync,
                  function.objcMethod == nil, !opaqueErrorProofTransfer, !errorProofBlocks.isEmpty
            else { return [:] }
            var calls: [UInt64: UInt64] = [:]
            for block in errorProofBlocks {
                guard let last = block.instructions.last, last.controlFlow == .return,
                      !normalReturnIsProven(at: last.address), !throwExits.contains(last.address),
                      !mergedThrowExits.contains(last.address),
                      let callIndex = block.instructions.lastIndex(where: { $0.controlFlow == .call })
                else { continue }
                let after = block.instructions[(callIndex + 1)...].dropLast()
                guard after.allSatisfy({ insn in
                    (insn.controlFlow ?? .sequential) == .sequential && insn.detail.map { !$0.writtenRegisterKeys.contains("x21") } == true
                }) else { continue }
                let call = block.instructions[callIndex]
                guard syncNoErrorPoints.contains(call.address),
                      let callee = DisassembledFunction.calleeName(of: call),
                      let calleeSignature = DisassembledFunction.splitSignature(callee),
                      calleeSignature.isThrowing, !calleeSignature.isAsync,
                      // A typed error does not travel as an `any Error` in
                      // x21; forwarding one is a box or a rethrow of it.
                      calleeSignature.thrownType == nil, signature.thrownType == nil
                else { continue }
                calls[last.address] = call.address
            }
            return calls
        }()

        // The same hand-on of a typed error, which the optimizer merges
        // into one `ret`: x21 is only a flag and the error travels in x0,
        // so both outcomes leave through two selects on the flag
        // (`cmp x21, #0; csel x21, x21, x8, eq; csinc x0, x9, x0, ne`).
        // Read as one outcome only where every half is proven: this
        // function's error travels in x0 and its result in x0 too, x21 was
        // zero going into the call, the exit's x21 is non-zero exactly
        // where that call threw, x0 where it threw is the callee's x0
        // whole, the callee throws the same type with a result in
        // registers (so its x0 at a throw is its error), and x0 where it
        // returned is built from its result. The value is that last lane.
        let typedForwards: [UInt64: (site: UInt64, value: AbstractValue)] = {
            // `typedErrorIsInX0` holds only for a synchronous Swift
            // declaration, and an integer result register only for a
            // direct result.
            guard let errorType = throwsSignature?.thrownType, typedErrorIsInX0,
                  functionReturnRegister == .integer
            else { return [:] }
            var forwards: [UInt64: (site: UInt64, value: AbstractValue)] = [:]
            for insn in function.instructions where insn.controlFlow == .return {
                let exit = insn.address
                guard let flag = analysis.exitErrorValues[exit], let result = analysis.exitValues[exit],
                      let lanes = Self.typedOutcomeLanes(result),
                      Self.isTypedOutcomeFlag(flag, ofCallAt: lanes.site),
                      syncNoErrorPoints.contains(lanes.site),
                      Self.isWholeTypedError(
                          lanes.threw, ofCallAt: lanes.site, errorType: errorType, enumCaseIndex: enumCaseIndex),
                      let call = function.instructions.first(where: { $0.address == lanes.site }),
                      let callee = DisassembledFunction.calleeName(of: call),
                      let calleeSignature = DisassembledFunction.splitSignature(callee),
                      calleeSignature.isThrowing, !calleeSignature.isAsync,
                      calleeSignature.thrownType == errorType,
                      Self.isPlainDeclarationHead(calleeSignature.head),
                      Self.resultIsProvenDirect(
                          calleeSignature.result, fieldMaps: typeFieldMaps,
                          enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex)
                else { continue }
                var calls = Set<UInt64>()
                collectCallResults(in: sanitizeValue(lanes.returned), into: &calls)
                guard calls.contains(lanes.site) else { continue }
                forwards[exit] = (lanes.site, lanes.returned)
            }
            return forwards
        }()

        /// What a forwarding `ret` returns when the callee did not throw,
        /// as a value: the caller's result register built from the call's
        /// result (`count() + 1`), or a String's two words that are the
        /// call's whole String result. Nil when the value is not the call's
        /// (`mov x0, #7`), or the result does not travel in those registers.
        func throwingForwardValue(at address: UInt64) -> AbstractValue? {
            if let typed = typedForwards[address] { return typed.value }
            guard let site = throwingForwardCalls[address] else { return nil }
            // A result through x8 is not read here.
            guard returnsDirectly else { return nil }
            if let register = functionReturnRegister {
                guard let raw = (register == .floating ? analysis.exitFloatValues : analysis.exitValues)[address]
                else { return nil }
                var calls = Set<UInt64>()
                collectCallResults(in: sanitizeValue(raw), into: &calls)
                return calls.contains(site) ? raw : nil
            }
            if swiftStringReturnCall(at: address) == site { return .callResult(site) }
            return nil
        }

        /// A forwarding `ret`'s value rendered, or nil when it is `?` or an
        /// unresolved call.
        func throwingForward(at address: UInt64) -> String? {
            guard let value = throwingForwardValue(at: address) else { return nil }
            let rendered = functionReturnRegister != nil
                ? renderReturnValue(value, before: address) : renderValue(value, depth: 0)
            guard rendered != "?", !rendered.contains("/* unresolved") else { return nil }
            return rendered
        }

        // Which calls' indirect results are read back by word anywhere that
        // renders: a return value, a call argument, a condition, a field store,
        // or a field-wise indirect return. Each such call is bound once.
        func collectWordSites(in value: AbstractValue, into sites: inout Set<UInt64>) {
            // Built on a typed call's flag, it renders as none.
            guard !Self.mentionsTypedFlag(value) else { return }
            switch value {
            case .indirectCallResultWord(let site, _):
                sites.insert(site)
            case .binary(_, let lhs, let rhs):
                collectWordSites(in: lhs, into: &sites)
                collectWordSites(in: rhs, into: &sites)
            case .unary(_, let operand):
                collectWordSites(in: operand, into: &sites)
            case .select(let condition, let whenTrue, let whenFalse):
                collectWordSites(in: condition, into: &sites)
                collectWordSites(in: whenTrue, into: &sites)
                collectWordSites(in: whenFalse, into: &sites)
            case .aggregate(let values):
                for value in values { collectWordSites(in: value, into: &sites) }
            default:
                break
            }
        }
        var wordSites = Set<UInt64>()
        for (address, value) in analysis.exitValues where returnsDirectly && normalReturnIsProven(at: address) { collectWordSites(in: value, into: &wordSites) }
        for (address, value) in analysis.exitFloatValues where returnsDirectly && normalReturnIsProven(at: address) { collectWordSites(in: value, into: &wordSites) }
        for value in analysis.branchConditions.values { collectWordSites(in: value, into: &wordSites) }
        for values in argumentsByAddress.values { for value in values { collectWordSites(in: value, into: &wordSites) } }
        // Context self is a value use too, including a field loaded from an
        // indirect result. Keep its producer at the original instruction even
        // for one adjacent use: a later presentation rewrite can hide the
        // consuming call, but must never hide the earlier evaluation with it.
        // The ABI-role map remains independent of presentation filtering.
        var contextSelfResultSites = Set<UInt64>()
        for value in selfValueBySite.values {
            collectWordSites(in: value, into: &wordSites)
            collectCallResults(in: value, into: &contextSelfResultSites)
        }
        for access in analysis.selfFieldAccesses.values {
            if let value = access.storedValue { collectWordSites(in: value, into: &wordSites) }
            for value in access.storedValues ?? [] { collectWordSites(in: value, into: &wordSites) }
        }
        for (address, exit) in analysis.exitIndirectResults where !returnsDirectly && !exit.poisoned && normalReturnIsProven(at: address) {
            // Words that reassemble one whole call result render as that call,
            // not field by field, so they bind nothing.
            guard exit.whole == nil, wholeCallResult(from: exit.stores) == nil else { continue }
            for store in exit.stores.values { collectWordSites(in: store.value, into: &wordSites) }
        }
        // Where the encoded return comes back: x0 for an integer, pointer
        // or object, v0 for one float or double. A struct of floats, one
        // of nine to sixteen bytes (`twoWordFieldReturn` aside) or one
        // returned through x8 is no one register: `-(double)scaled:` and
        // a 40-byte `-(S5)big` read `return self`.
        let objcReturnType = function.objcMethod.flatMap { ObjCArgumentABI.returnType(encoding: $0.typeEncoding) }
        let objcReturnsInX0 = objcReturnType.map(ObjCArgumentABI.takesOneXRegister) == true
        let objcReturnsOneFloat = function.objcMethod?.returnsOneFloat == true
        // An ARC method returning an object exits through a tail branch,
        // `b objc_autoreleaseReturnValue`, not a `ret`, and renders that
        // branch as `return <x0>`. The use counter and the renderer both
        // ask this one question (through `objcReturnValue`), so a return
        // the renderer prints is always a counted use: missed, the
        // configured object of
        // `f = [[X alloc] init]; f.limit = v; return f` had one use left,
        // inlined, and read as two allocations.
        func objcPassthroughReturnValue(at insn: Instruction) -> AbstractValue? {
            guard function.objcMethod.map({ !$0.returnsVoid }) == true,
                  objcReturnsInX0 || objcReturnsOneFloat,
                  insn.controlFlow == .branch,
                  let callee = calleeByAddress[insn.address],
                  insn.facts.arcIdentityContract,
                  passthroughReturnHelpers.contains(where: callee.hasPrefix),
                  let raw = analysis.exitValues[insn.address]
            else { return nil }
            let exit = sanitizeValue(raw)
            return exit == .unknown ? nil : exit
        }
        // What an Objective-C exit returns, read from the register the
        // encoding puts the result in: a `ret`'s x0 or v0, or a passthrough
        // branch's x0. Anything else is nil. x0 in a method that returns in
        // v0, v1.. or through x8 is whatever the last call left there, so
        // `sinkL(1); return 2.5` must not read that call as the result.
        func objcReturnValue(at insn: Instruction) -> AbstractValue? {
            guard insn.controlFlow == .return else { return objcPassthroughReturnValue(at: insn) }
            guard function.objcMethod.map({ !$0.returnsVoid }) == true,
                  objcReturnsInX0 || objcReturnsOneFloat,
                  let raw = (objcReturnsInX0 ? analysis.exitValues : analysis.exitFloatValues)[insn.address]
            else { return nil }
            let exit = sanitizeValue(raw)
            if objcReturnsOneFloat {
                let code = function.objcMethod?.typeEncoding.first { !"rnNoORVA".contains($0) }
                let value = ValueTracer.floatOperand(exit, bits: code == "f" ? 32 : 64)
                return value == .unknown ? nil : value
            }
            return exit == .unknown ? nil : exit
        }
        // A direct call result rendered in more than one place (a branch
        // condition and the return, two arguments) is one evaluation; spelled
        // out at each use it reads as the call running once per use:
        // `if ((sink(arg0) + …) < 0) { trap() } else { return (sink(arg0) << 1) }`
        // for one `bl sink`. Bound like a word-read result, it is `let rN`
        // once and `rN` everywhere. The idea is the pre-merge stash's
        // (983aa25, `let call_<addr>`); the binding is the existing one.
        var directUses: [UInt64: Int] = [:]
        var directConsumers: [UInt64: Set<UInt64>] = [:]
        func countDirectUses(_ value: AbstractValue, at consumer: UInt64) {
            // A value built on a typed call's flag renders as none
            // (`sanitizeValue`), so the calls in it are not read here:
            // counted, `catchTOne` bound a result nothing printed
            // (`let r0 = tOneInt(arg0)` over `return ?`).
            guard !Self.mentionsTypedFlag(value) else { return }
            countRenderedUses(value, at: consumer)
        }
        func countRenderedUses(_ value: AbstractValue, at consumer: UInt64) {
            switch value {
            case .callResult(let site):
                guard !nonScalarObjCResultSites.contains(site), !adoptedObjCSuperResults.contains(site) else { return }
                directUses[site, default: 0] += 1
                directConsumers[site, default: []].insert(consumer)
            case .binary(_, let lhs, let rhs): countRenderedUses(lhs, at: consumer); countRenderedUses(rhs, at: consumer)
            case .unary(_, let operand): countRenderedUses(operand, at: consumer)
            case .select(let condition, let whenTrue, let whenFalse):
                countRenderedUses(condition, at: consumer); countRenderedUses(whenTrue, at: consumer); countRenderedUses(whenFalse, at: consumer)
            case .aggregate(let values): values.forEach { countRenderedUses($0, at: consumer) }
            default: break
            }
        }
        // What x0 holds at a return no signature or caller describes
        // (`Exit.unprovenResult`), and the calls it is built from. Each is
        // bound at its own instruction, so the comment reads `x0 = (r0 +
        // arg1)` and the call is spelled once: inline in the comment,
        // `pthread_main_np()` read as called twice. The result of the last
        // call alone is no evidence of a result (every function ending in a
        // call leaves it), nor is an untouched first argument.
        let unprovenResultEligible = function.objcMethod == nil && functionReturnRegister == nil
            && function.asyncFunclet == nil && !Self.isSwiftMangled(function.symbol)
            && !DisassembledFunction.signatureKnown(displayName: function.analysisDisplayName, objcSignature: nil)
            && registerSummaries[function.startAddress]?.resultEvidence != true
        var unprovenResults: [UInt64: (value: AbstractValue, calls: Set<UInt64>)] = [:]
        if unprovenResultEligible, returnsDirectly {
            for insn in function.instructions where isReturn(insn) {
                guard let raw = analysis.exitValues[insn.address],
                      case let exit = sanitizeValue(raw), exit != .unknown, exit != .argument(0)
                else { continue }
                if Self.isLeftoverResult(exit) { continue }
                var calls = Set<UInt64>()
                guard Self.isCallFreeValue(exit, callSites: &calls) else { continue }
                unprovenResults[insn.address] = (exit, calls)
                countDirectUses(exit, at: insn.address)
            }
        }
        let unprovenResultCalls = unprovenResults.values.reduce(into: Set<UInt64>()) { $0.formUnion($1.calls) }
        // A call with no name (an unresolved `blr`) renders its arguments and
        // consumes the results in them like any other call, so it uses them:
        // skipped here, a result it took was neither bound nor shown, and
        // read as evaluated at the indirect call, after the calls between.
        for (address, values) in argumentsByAddress {
            let callee = calleeByAddress[address]
            // The runtime predicate renders its object even though the call
            // is bookkeeping. Its producer must stay before any intervening
            // effect, just like an argument of an ordinary rendered call.
            if let callee, DisassembledFunction.isUniquenessCheck(callee) {
                values.prefix(1).forEach { countDirectUses($0, at: address) }
                continue
            }
            if let callee, isRuntimeNoise(callee, at: address) { continue }
            (callee.map { normalizedArguments(callee: $0, values: values, at: address) } ?? values)
                .forEach { countDirectUses($0, at: address) }
            if let value = valueSelfBySite[address] { countDirectUses(value, at: address) }
        }
        for (address, value) in selfValueBySite { countDirectUses(value, at: address) }
        for (address, value) in analysis.branchConditions { countDirectUses(value, at: address) }
        // Declining a complete comparison does not erase a known operand's
        // producer. The text condition path may still use that saved result;
        // existing ordering checks must see it before deciding to inline.
        for (address, producers) in analysis.unresolvedBranchCallResults {
            for producer in producers { countDirectUses(.callResult(producer), at: address) }
        }
        for insn in function.instructions where insn.controlFlow == .branch && insn.branchTarget == nil
            && function.switchTargets[insn.address] == nil && !asyncReturns.contains(insn.address) {
            if let target = analysis.indirectControlFlowTargets[insn.address] { countDirectUses(target, at: insn.address) }
        }
        for insn in function.instructions {
            if let target = functionValueTarget(at: insn) { countDirectUses(target, at: insn.address) }
        }
        for (address, access) in analysis.selfFieldAccesses {
            if let values = access.storedValues { values.forEach { countDirectUses($0, at: address) } }
            else if let value = access.storedValue { countDirectUses(value, at: address) }
        }
        if function.objcMethod.map({ !$0.returnsVoid }) == true {
            for insn in function.instructions {
                objcReturnValue(at: insn).map { countDirectUses($0, at: insn.address) }
            }
        } else if function.objcMethod == nil, returnsDirectly,
                  let register = functionReturnRegister {
            for insn in function.instructions where isReturn(insn) && normalReturnIsProven(at: insn.address) && !throwExits.contains(insn.address) {
                (register == .floating ? analysis.exitFloatValues : analysis.exitValues)[insn.address]
                    .map { countDirectUses(returnsNarrowInteger ? typedReturnValue($0) : $0, at: insn.address) }
            }
        }
        // A String returned whole from a call uses that call, so one with an
        // effect between them is bound, not moved to the `return`.
        if function.objcMethod == nil, returnsDirectly {
            for insn in function.instructions where isReturn(insn) && normalReturnIsProven(at: insn.address) && !throwExits.contains(insn.address) {
                swiftStringReturnCall(at: insn.address).map { countDirectUses(.callResult($0), at: insn.address) }
            }
        }
        // A whole indirect result is also evaluated at its producer. Count
        // the same values the return later consumes, so a call/effect between
        // producer and return forces the existing binding at the original PC.
        // Otherwise `makePacket(); effect(); ret` rendered as
        // `effect(); return makePacket()` after suppressing the producer.
        if function.objcMethod == nil, !returnsDirectly {
            for insn in function.instructions where insn.controlFlow == .return && normalReturnIsProven(at: insn.address) {
                let values = Probe.muted { indirectReturn(at: insn.address)?.consumedValues } ?? []
                for value in values { countDirectUses(value, at: insn.address) }
            }
        }
        for address in throwingForwardCalls.keys {
            throwingForwardValue(at: address).map { countDirectUses($0, at: address) }
        }
        for address in asyncReturns where normalReturnIsProven(at: address) && !throwExits.contains(address) {
            let value = asyncReturnRegister == .floating ? analysis.exitFloatValues[address] : analysis.exitValues[address]
            if asyncReturnRegister != nil, let value {
                countDirectUses(returnsNarrowInteger ? typedReturnValue(value) : value, at: address)
            }
        }
        // A single use may inline only inside the same basic block without
        // crossing another call, a memory access, or an unknown instruction.
        // Otherwise moving an evaluation to its use changes when (or whether)
        // it runs. Bind it at the original instruction instead.
        var location: [UInt64: (block: Int, index: Int)] = [:]
        let bindingBlocks = cfg.basicBlocks(of: function, consumer: "result-bindings")
        for (block, body) in bindingBlocks.enumerated() {
            for (index, insn) in body.instructions.enumerated() { location[insn.address] = (block, index) }
        }
        func crossesEffect(_ site: UInt64) -> Bool {
            guard let producer = location[site] else { return true }
            return (directConsumers[site] ?? []).contains { address in
                guard let consumer = location[address], consumer.block == producer.block,
                      consumer.index > producer.index else { return true }
                return bindingBlocks[producer.block].instructions[(producer.index + 1)..<consumer.index].contains(where: Self.isOrderingEffect)
            }
        }
        let reusedCalls = directUses.compactMap { site, uses -> UInt64? in
            // A query may itself hit the expression depth limit or have
            // no rendered use. Keep its effectful object producer at the call
            // site even then; consuming it inside the hidden query loses it.
            let feedsUniquenessCheck = (directConsumers[site] ?? []).contains {
                calleeByAddress[$0].map(DisassembledFunction.isUniquenessCheck) == true
            }
            guard uses > 1 || contextSelfResultSites.contains(site) || crossesEffect(site) || feedsUniquenessCheck
                    || unprovenResultCalls.contains(site),
                  let callee = calleeByAddress[site],
                  // A uniqueness predicate is a value read at this call, not
                  // a fresh query to repeat after a reference-count change.
                  (!isRuntimeNoise(callee, at: site) || DisassembledFunction.isUniquenessCheck(callee)),
                  !DisassembledFunction.isGenericPlumbingCallee(callee,
                    bodyProjectsBoxedExistential: projectionBodySites.contains(site)),
                  DisassembledFunction.arrayLiteralPlaceholder(callee: callee) == nil,
                  DisassembledFunction.castPassthroughIndex(of: callee) == nil,
                  // Rendered as `a == b` by renderBoolean before any binding is
                  // read: the synthesized equality is pure, and a `let` for it
                  // would never be used.
                  // A message of that spelling with a two-word result is
                  // no comparison, and both its members read the binding.
                  !callee.contains("__derived_enum_equals") || twoWordObjCResultSites.contains(site)
            else { return nil }
            // A literal-to-String conversion is pure compiler lowering. Keep
            // it visible to the interpolation folder; arbitrary String
            // initializers, including user conversions, are still bound.
            if callee.hasPrefix("Swift.String.init("),
               let values = argumentsByAddress[site], values.count == 3,
               case .address(let address) = values[0], case .immediate(let count) = values[1],
               case .immediate(1) = values[2],
               let literal = ReferenceResolver.rawCString(at: address, in: resolver.machO, ranges: resolver.fileRanges),
               UInt64(literal.utf8.count) == count { return nil }
            return site
        }
        // A result stored to memory is named at the store, so its call is
        // bound: spelled out there it would read as a second call, and
        // spelled as its register (`mem64[arg1] = x0`) it said nothing.
        var storedCalls = Set<UInt64>()
        // Only a store to a raw address. A store into `self` names its
        // field and spells its call in place (`self.count = plain(arg0)`),
        // and a spill is no statement at all.
        for write in analysis.memoryWrites.values where write.kind == "address" {
            switch write.base {
            case .selfPointer, .selfField: continue
            default: break
            }
            for value in write.values { collectCallResults(in: sanitizeValue(value), into: &storedCalls) }
        }
        // Only a callee whose own Swift signature says which register its
        // whole result is in: a runtime entry point's or an unnamed body's
        // x0 is whatever the store happens to read.
        storedCalls = storedCalls.filter { site in
            guard let callee = calleeByAddress[site] else { return false }
            switch Self.callResultBank(of: callee, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex,
                                       fieldMaps: typeFieldMaps, cache: callResultBanks) {
            case .integer, .floating, .scalarFloating, .integerField, .floatingField: return true
            case .notOneRegister, .unknown: return false
            }
        }
        reusedResultSites = Set(reusedCalls).subtracting(wordSites)
        for (index, site) in wordSites.union(reusedCalls).union(storedCalls).sorted().enumerated() {
            boundResultSites[site] = "r\(index)"
        }

        var consumedCallResults = Set<UInt64>()
        for insn in function.instructions where insn.controlFlow == .branch && insn.branchTarget == nil
            && function.switchTargets[insn.address] == nil && !asyncReturns.contains(insn.address) {
            if let target = analysis.indirectControlFlowTargets[insn.address] { collectCallResults(in: target, into: &consumedCallResults) }
        }
        for insn in function.instructions {
            if let target = functionValueTarget(at: insn) { collectCallResults(in: target, into: &consumedCallResults) }
        }
        for access in analysis.selfFieldAccesses.values {
            if let value = access.storedValue {
                collectCallResults(in: value, into: &consumedCallResults)
            }
            for value in access.storedValues ?? [] {
                collectCallResults(in: value, into: &consumedCallResults)
            }
        }
        for insn in function.instructions {
            // A call result is consumed by a call that renders it, so only
            // the arguments that render count. Read from the raw registers, a
            // result the callee does not take was marked consumed and printed
            // nowhere: `bump(void)` dropping a stale x0 erased `pick(twice(x))`.
            if sites[insn.address] != nil,
               DisassembledFunction.calleeName(of: insn)
                .map({ !isRuntimeNoise($0, at: insn.address) }) ?? true {
                let values = argumentsByAddress[insn.address] ?? []
                var rendered = calleeByAddress[insn.address]
                    .map { normalizedArguments(callee: $0, values: values, at: insn.address) } ?? values
                // A send prints its receiver and one argument per colon, and
                // a register past those only for a variadic selector: a call
                // whose result reached only x3 of an untyped `setSpan:` (an
                // NSRange in x2 and x3) was taken as printed and printed
                // nowhere.
                if let callee = calleeByAddress[insn.address],
                   let selector = selectorName(callee: callee, arguments: values)
                    ?? DisassembledFunction.MessageSend.directMethodSelector(callee),
                   !isVariadicObjCSelector(selector) {
                    rendered = Array(rendered.prefix(2 + selector.filter { $0 == ":" }.count))
                }
                for value in rendered {
                    collectCallResults(in: value, into: &consumedCallResults)
                }
                // A value method's `self` words render with the call, so a
                // call result among them is consumed there: left out,
                // `memcpy(local_48, ?, 40)` printed once as a statement and
                // again as `Circle.area.getter(self: memcpy(…))`.
                if let value = valueSelfBySite[insn.address] {
                    collectCallResults(in: value, into: &consumedCallResults)
                }
            }
            // A tail call's own arguments were taken above: x0 at the branch
            // is one of them or nothing, never the method's result.
            if let value = objcReturnValue(at: insn) {
                collectCallResults(in: value, into: &consumedCallResults)
            } else if function.objcMethod == nil, isReturn(insn),
                      normalReturnIsProven(at: insn.address),
                      !throwExits.contains(insn.address), returnsDirectly,
                      let returnRegister = functionReturnRegister {
                // A Swift return that is a call's result consumes it, so the call
                // isn't also printed as its own statement above the `return`.
                let value = returnRegister == .floating
                    ? analysis.exitFloatValues[insn.address]
                    : analysis.exitValues[insn.address]
                if let value { collectCallResults(in: typedReturnValue(value), into: &consumedCallResults) }
            } else if function.objcMethod == nil, isReturn(insn),
                      normalReturnIsProven(at: insn.address),
                      !throwExits.contains(insn.address), returnsDirectly,
                      let site = swiftStringReturn(at: insn.address)?.consumedSite {
                // A String return that is a call's whole result consumes it.
                consumedCallResults.insert(site)
            } else if let value = throwingForwardValue(at: insn.address) {
                // So does a forwarded throwing call.
                collectCallResults(in: value, into: &consumedCallResults)
            } else if asyncReturns.contains(insn.address), normalReturnIsProven(at: insn.address), !throwExits.contains(insn.address),
                      let returnRegister = asyncReturnRegister {
                let value = returnRegister == .floating
                    ? analysis.exitFloatValues[insn.address]
                    : analysis.exitValues[insn.address]
                if let value { collectCallResults(in: typedReturnValue(value), into: &consumedCallResults) }
            } else if function.objcMethod == nil, insn.controlFlow == .return, !returnsDirectly,
                      normalReturnIsProven(at: insn.address), let indirect = indirectReturn(at: insn.address) {
                // Likewise an indirect return built from a call's result (the
                // whole buffer, or its words) consumes that call, and the memory
                // helpers that copied or zeroed the result buffer are the return
                // statement's own plumbing, not statements of their own.
                for value in indirect.consumedValues { collectCallResults(in: value, into: &consumedCallResults) }
                for (address, site) in sites where address < insn.address {
                    guard let callee = calleeByAddress[address], Self.isMemoryHelper(callee),
                          let destination = site.arguments.first
                    else { continue }
                    switch destination {
                    case .indirectResultPointer, .indirectResultField: consumedCallResults.insert(address)
                    default: break
                    }
                }
            }
        }

        // A bound call is materialized by its `let` statement, never folded into
        // a use, so it stays out of the consumed set whatever referenced it.
        consumedCallResults.subtract(boundResultSites.keys)

        // The property a `_modify` accessor's ramp exposes, when this function is
        // one. A `yield_once` coroutine returns its yielded value in x1 (the ramp
        // result is `{ continuation, yields… }`, continuation first); for a stored
        // property that value is `&self.field`. The `.resume.N` continuation
        // yields nothing, so it is excluded. Only the ramp of a `_modify` (never a
        // `.read`, whose yield is a borrowed value, not an address) is recognized.
        let modifyProperty: String? = {
            guard let name = function.analysisName, !name.contains(".resume") else { return nil }
            let base = name.range(of: " : ").map { String(name[..<$0.lowerBound]) } ?? name
            guard base.hasSuffix(".modify") else { return nil }
            let property = base.dropLast(".modify".count)
            guard let dot = property.lastIndex(of: "."),
                  case let leaf = String(property[property.index(after: dot)...]), !leaf.isEmpty
            else { return nil }
            return leaf
        }()

        var observedReturnPaths: [UInt64: AbstractValue]?
        let scalarTailReturns = Self.scalarTailReturnSites(
            in: function, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, cfg: cfg,
            isInImageFunction: { registerSummaries[$0] != nil },
            provenSignature: { target, printed in
                guard case .proven(let layout) = resolver.specializationClause(at: target, printedName: printed)
                else { return nil }
                return layout.signature
            })
        // A tail call that is the return prints its arguments whatever the
        // callee, runtime bookkeeping included (`return swift_retain(make())`
        // for `bl make; b swift_retain`). A call among them is printed
        // there, once: left out of the consumed set it was also a statement
        // of its own, and one `bl` read as two calls.
        for site in scalarTailReturns.sorted() {
            guard let callee = calleeByAddress[site], isRuntimeNoise(callee, at: site) else { continue }
            let values = argumentsByAddress[site] ?? []
            for value in normalizedArguments(callee: callee, values: values, at: site) {
                collectCallResults(in: value, into: &consumedCallResults)
            }
        }
        consumedCallResults.subtract(boundResultSites.keys)
        func returnPath(at address: UInt64) -> ProbeValue {
            if observedReturnPaths == nil { observedReturnPaths = Probe.returnPathConditions(analysis, of: function, cfg: cfg) }
            return .abstractValue(observedReturnPaths?[address] ?? .unknown)
        }
        /// `mem64[base + 0x10] = value`, one per stored register, its width the
        /// bits the instruction stores. An assignment, not a call: a call's
        /// arguments are filtered as plumbing, and `store64(r0 + 0x38, type
        /// metadata for Swift.Int)` lost its value that way. A part the
        /// tracer did not prove names the instruction's register (`x0`, its
        /// Whether a store fills a new callee async context's header: its
        /// Parent (+0) and ResumeParent (+8), in a block `swift_task_alloc`
        /// just returned (swift/lib/IRGen/GenCall.cpp, the caller
        /// initializes both). Async-call bookkeeping, as the `stp x22,
        /// resume, [x0]` that -O emits is: at -Onone the compiler moves the
        /// block into x22 first and stores each word alone, and the
        /// ResumeParent store surfaced as `mem64[x22 + 0x8] = (1) await
        /// resume partial function for …`.
        func isCalleeContextHeader(_ write: MemoryWrite) -> Bool {
            guard case .callResult(let site) = write.base, write.indexRegister == nil, !write.indexed,
                  write.displacement >= 0, write.displacement + Int64(write.values.count * write.bytes) <= 16,
                  let call = function.instructions.first(where: { $0.address == site }),
                  DisassembledFunction.calleeName(of: call) == "swift_task_alloc"
            else { return false }
            return true
        }

        /// value at the store); an indexed address is `base[?]`.
        func memoryWriteStatement(_ write: MemoryWrite) -> String {
            func rendered(_ value: AbstractValue, register: String?, stored: Bool = false) -> String {
                // A call's result is named by its register here: spelled out,
                // `mem64[r0 + 0x28] = makeBox()` read as a second call.
                // The value stored is the exception where every result in
                // it is bound: its name is no second call.
                var calls = Set<UInt64>()
                collectCallResults(in: value, into: &calls)
                if !calls.isEmpty, !(stored && calls.allSatisfy({ boundResultSites[$0] != nil })) {
                    return register ?? "?"
                }
                let text = renderValue(sanitizeValue(value), depth: 0)
                return text == "?" || text.isEmpty ? (register ?? "?") : text
            }
            var base = rendered(write.base, register: write.baseRegister)
            if let register = write.indexRegister {
                let index = rendered(write.index, register: register)
                base += write.indexShift == 0 ? " + \(index)" : " + (\(index) << \(write.indexShift))"
            }
            return zip(write.values, write.valueRegisters).enumerated().map { index, pair in
                let (value, register) = pair
                let offset = write.displacement + Int64(index * write.bytes)
                if let field = Self.classArgumentFieldTarget(of: write, offset: offset, maps: classArgumentFieldMaps) {
                    return "\(field) = \(rendered(value, register: register))"
                }
                let address = offset == 0 ? base
                    : offset > 0 ? "\(base) + 0x\(String(offset, radix: 16))" : "\(base) - 0x\(String(-offset, radix: 16))"
                return "mem\(write.bytes * 8)[\(address)] = \(rendered(value, register: register, stored: true))"
            }.joined(separator: "; ")
        }

        /// The tag a throwing path stored through the typed-error buffer:
        /// the last store before `address` in its own block, when that is
        /// one byte at the buffer's start with a known value and nothing
        /// after it can have changed it. A call or any other store in
        /// between declines.
        let errorBufferBlocks = typedErrorBufferRegister == nil ? []
            : cfg.basicBlocks(of: function, consumer: "typed-error-buffer")
        func typedErrorBufferTag(before address: UInt64) -> Int? {
            guard let block = errorBufferBlocks.first(where: { $0.instructions.contains { $0.address == address } })
            else { return nil }
            for insn in block.instructions.reversed() where insn.address <= address {
                if insn.controlFlow == .call { return nil }
                guard let write = analysis.memoryWrites[insn.address] else { continue }
                guard write.base == .typedErrorBuffer, write.displacement == 0, write.bytes == 1,
                      !write.indexed, write.indexRegister == nil, write.values.count == 1,
                      case .immediate(let bits) = write.values[0], let tag = Int(exactly: bits)
                else { return nil }
                return tag
            }
            return nil
        }

        let signatureKnown = DisassembledFunction.signatureKnown(
            displayName: function.analysisDisplayName, objcSignature: function.objcMethod?.signature)
        // Whether each exit's indirect result renders as its return value.
        let everyExitRendersResult = !analysis.exitIndirectResults.isEmpty
            && analysis.exitIndirectResults.keys.allSatisfy { indirectReturn(at: $0) != nil }
        let instructions = function.instructions.map { insn -> Instruction in
            var sourceNotes: [String] = []
            var sourceType = insn.sourceType
            // Each exit is a note and a fact, appended in step; the
            // instruction carries `Exit.carried(from:)` of them.
            var exits: [Instruction.Exit] = []
            func noteExit(_ exit: Instruction.Exit) {
                exits.append(exit)
                sourceNotes.append(exit.note)
            }
            // A `return …` or `throw …` note, not a throwing function's verdict.
            var notedReturnOrThrow: Bool { exits.contains { $0 != .unclassified && $0 != .normal(nil) } }
            var notedThrow: Bool { exits.contains { if case .throw = $0 { true } else { false } } }
            var notedForward: Bool { exits.contains { if case .forwarded = $0 { true } else { false } } }
            // Each statement is a note and a fact, appended in step; the
            // instruction carries the first, as the notes' order gave it.
            var statements: [Instruction.Statement] = []
            func noteStatement(_ statement: Instruction.Statement) {
                statements.append(statement)
                sourceNotes.append(statement.text)
            }
            var yields: Bool { statements.contains { if case .yield = $0 { true } else { false } } }
            // Every other fact is set beside its note. A fact the passes
            // before this one proved (a self dispatch) is kept.
            var facts = insn.facts
            facts.callBeforeReturn = nil

            // A `self` field access: the differentiator. `ldp x19, x20, [x20,
            // #0x20]` inside Dog.breed.getter is a 16-byte read of self.breed.
            if let access = analysis.selfFieldAccesses[insn.address] {
                if access.isWrite, !access.isAddressOf, let write = registerWrite(access) {
                    noteStatement(Self.fieldWriteStatement(write))
                } else if let field = fieldInfo(at: access.offset, bytes: access.bytes) {
                    sourceType = field.type
                    let name = field.names.count == 1
                        ? field.names[0] : "{\(field.names.joined(separator: ", "))}"
                    if access.isAddressOf {
                        sourceNotes.append("&\(fieldPath(name))")
                    } else if access.isWrite {
                        noteStatement(Self.fieldWriteStatement(fieldWrite(access, field: field)))
                    } else {
                        // A load of part of a field reads that byte range.
                        var readPath = fieldPath(name)
                        if field.names.count == 1, let fieldMap,
                           case .success(.part(let partName, let partType, let subOffset, let bytes)) =
                            fieldMap.lookup(offset: access.offset, bytes: max(access.bytes, 1)) {
                            readPath = fieldPath(memberPath(partName, type: partType, subOffset: subOffset, bytes: bytes))
                        }
                        facts.fieldRead = readPath
                        sourceNotes.append(readPath)
                    }
                }
            }

            // A store nothing above described still writes memory. Unshown,
            // a setter rendered as an empty body: the compiler-grounded audit
            // found 320 of 4,165 stripped swift-syntax functions empty or a
            // bare `return` while their code stored to memory.
            // An indirect-result write is the function's result: shown by its
            // return when a signature says what is returned and every exit
            // renders it, and only here otherwise. A return that could not
            // be rebuilt reads `return ?`, and the stores were all it said.
            if let detail = insn.detail, ValueTracer.plainStoreIDs.contains(detail.id.rawValue) {
                let level: String
                if let write = analysis.memoryWrites[insn.address] {
                    let shown = write.kind == "address"
                        || (write.kind == "result" && !(signatureKnown && everyExitRendersResult))
                    level = isCalleeContextHeader(write) ? "context"
                        : !shown ? write.kind : !statements.isEmpty ? "semantic"
                        : write.indexed ? "unresolved" : "address"
                    if level == "address" { noteStatement(.assignment(memoryWriteStatement(write))) }
                } else {
                    level = "unanalysed"
                }
                Probe.record(.memoryWrite, at: insn.address, ["level": .label(level)])
            }

            // Parsed once per call or branch above; nil for anything else,
            // where no use below applies.
            let callee = calleeByAddress[insn.address]
            let isObjCNonVoid = function.objcMethod.map { !$0.returnsVoid } == true
            if scalarTailReturns.contains(insn.address), let callee {
                // A tail call keeps the caller's x20, so a method's receiver
                // is there exactly as for a `bl`: `b C.me` from a method of C
                // is `return me(self: self)`, and without it read
                // `return C.me()`, a call with no receiver.
                let call = callExpression(
                    callee: callee, values: argumentsByAddress[insn.address] ?? [], site: insn.address,
                    selfText: selfValueBySite[insn.address].map { renderValue($0, depth: 0) })
                let raw = AbstractValue.callResult(insn.address)
                let projected = returnsNarrowInteger ? typedReturnValue(raw) : raw
                if returnsNarrowInteger, projected != raw {
                    if projected == .unknown {
                        facts.callBeforeReturn = call
                        sourceNotes.append("call-before-return: \(call)")
                    }
                    noteExit(.normal(renderReturnValue(raw, before: insn.address)))
                } else {
                    noteExit(.normal(call))
                }
            }
            if isObjCNonVoid, insn.controlFlow == .return, let field = twoWordFieldReturn(at: insn.address) {
                noteExit(.normal(field))
            } else if isObjCNonVoid, insn.controlFlow == .return, let exit = objcReturnValue(at: insn) {
                // A float constant is its value, not its bit pattern.
                if objcReturnsOneFloat {
                    let type = function.objcMethod?.typeEncoding.first { !"rnNoORVA".contains($0) } == "f"
                        ? "Swift.Float" : "Swift.Double"
                    noteExit(.normal(renderReturnValue(Self.floatingPointValue(exit, type: type), before: insn.address)))
                } else {
                    noteExit(.normal(renderReturnValue(exit, before: insn.address)))
                }
            } else if isObjCNonVoid, objcReturnsInX0 || objcReturnsOneFloat {
                if insn.controlFlow == .branch, let callee {
                    if let passthrough = objcPassthroughReturnValue(at: insn) {
                        noteExit(.normal(renderReturnValue(passthrough, before: insn.address)))
                    } else if insn.facts.arcIdentityContract, passthroughReturnHelpers.contains(where: callee.hasPrefix) {
                        // Its declared nonvoid exit remains a value exit even
                        // when the forwarded object is unknown or absent.
                        noteExit(.normal("?"))
                    } else if twoWordObjCResultSites.contains(insn.address) {
                        // A tail send hands this method's caller the
                        // send's x0, its first member, never the struct:
                        // `b objc_msgSend$range:` in a method returning a
                        // long read `return [self range:arg0]`.
                        let inTheSameBank = twoDoubleObjCResultSites.contains(insn.address)
                            ? objcReturnType == "d" : objcReturnsInX0
                        if inTheSameBank, let values = argumentsByAddress[insn.address] {
                            let send = callExpression(callee: callee, values: values, site: insn.address)
                            noteExit(.normal("\(send).\(ValueTracer.resultWordNames[0])"))
                        }
                    } else if analysis.exitValues[insn.address] != nil,
                              !isRuntimeNoise(callee, at: insn.address),
                              !nonScalarObjCResultSites.contains(insn.address),
                              let values = argumentsByAddress[insn.address] {
                        noteExit(.normal(callExpression(callee: callee, values: values, site: insn.address)))
                    }
                }
            }
            // A struct of floats comes back in v0-v3, so a tail call to a C
            // function declared to return a struct forwards it whole:
            // `return CGRectInset(…)`.
            if isObjCNonVoid, exits.isEmpty, insn.controlFlow == .branch, let callee,
               function.objcMethod?.returnsFloatAggregate == true,
               namedABISites.contains(insn.address), DisassembledFunction.cPrototype(of: callee)?.result == "s",
               let values = argumentsByAddress[insn.address] {
                noteExit(.normal(callExpression(callee: callee, values: values, site: insn.address)))
            }
            if isObjCNonVoid, insn.controlFlow == .return, exits.isEmpty {
                noteExit(.normal("?"))
            }

            // A Swift function surfaces its return value too — the reason a pure
            // leaf like `Point.distance` otherwise shows nothing. Only a real
            // `ret` (a tail-call branch's x0/v0 hold the callee's arguments, not a
            // result) and only return types delivered in one value register, so a
            // stale register is never printed as a fabricated return.
            if mergedThrowEnds.contains(insn.address) {
                facts.thenThrows = true
                // Named under the same proof as a throw at its own exit.
                if let errorType = throwsSignature?.thrownType, typedErrorIsInX0, !typedErrorX0IsInactive,
                   case .immediate(let tag)? = mergedThrowValues[insn.address].map(sanitizeValue),
                   tag <= UInt64(Int.max),
                   let caseName = enumCaseIndex.caseName(ofEnum: errorType, tag: Int(tag)) {
                    facts.thrownValue = "\(errorType).\(caseName)"
                } else if let errorType = throwsSignature?.thrownType, typedErrorBufferRegister != nil,
                          let tag = typedErrorBufferTag(before: insn.address),
                          let caseName = enumCaseIndex.caseName(ofEnum: errorType, tag: tag) {
                    facts.thrownValue = "\(errorType).\(caseName)"
                }
                sourceNotes.append(DisassembledFunction.thenThrowPrefix + (facts.thrownValue ?? "?"))
            }
            if let target = errorEdgeThrows[insn.address] {
                facts.errorEdge = target
                sourceNotes.append("\(DisassembledFunction.errorEdgeNote)0x\(String(target, radix: 16))")
            }
            if throwExits.contains(insn.address) {
                // The normal result and typed error share native return
                // registers only when both qualify for the combined schema.
                // x0 names the case where that is proven, never where it
                // is merely not disproven: under the indirect schema x0
                // is undefined and may hold any other case's tag.
                var thrown = "?"
                if let errorType = throwsSignature?.thrownType, typedErrorIsInX0, !typedErrorX0IsInactive,
                   case .immediate(let tag)? = analysis.exitValues[insn.address].map(sanitizeValue),
                   tag <= UInt64(Int.max),
                   let caseName = enumCaseIndex.caseName(ofEnum: errorType, tag: Int(tag)) {
                    thrown = "\(errorType).\(caseName)"
                } else if let errorType = throwsSignature?.thrownType, typedErrorBufferRegister != nil,
                          let tag = typedErrorBufferTag(before: insn.address),
                          let caseName = enumCaseIndex.caseName(ofEnum: errorType, tag: tag) {
                    // The other schema: the error went through its buffer.
                    thrown = "\(errorType).\(caseName)"
                } else if throwsSignature?.thrownType == nil,
                          let error = analysis.exitErrorValues[insn.address].map(sanitizeValue),
                          willThrowErrors.contains(where: { $0.value == error }), !isErrorBox(error) {
                    // An untyped error is one pointer in x21: the value
                    // `swift_willThrow` was given is what is thrown. A fresh
                    // `swift_allocError` box is no source value (its payload
                    // is stored into it afterwards), so it stays `?`.
                    thrown = renderValue(error, depth: 0)
                }
                noteExit(.throw(thrown))
            } else if function.objcMethod == nil, isReturn(insn), returnsDirectly,
               normalReturnIsProven(at: insn.address), let returnRegister = functionReturnRegister {
                let rawExit = returnRegister == .floating
                    ? analysis.exitFloatValues[insn.address]
                    : analysis.exitValues[insn.address]
                if let rawExit {
                    let exit = sanitizeValue(rawExit)
                    if exit != .unknown {
                        noteExit(.normal(renderReturnValue(exit, before: insn.address)))
                    }
                }
            } else if function.objcMethod == nil, isReturn(insn), normalReturnIsProven(at: insn.address),
                      let buffer = tupleResultBufferElement,
                      let direct = analysis.exitValues[insn.address].map(sanitizeValue), direct != .unknown {
                // One element was written through its buffer; the other
                // is x0.
                var elements = ["result.\(buffer)", "result.\(buffer)"]
                elements[1 - buffer] = renderReturnValue(direct, before: insn.address)
                noteExit(.normal("(\(elements.joined(separator: ", ")))"))
            } else if function.objcMethod == nil, isReturn(insn), returnsDirectly,
                      normalReturnIsProven(at: insn.address), let returnTypeName,
                      let field = swiftTwoWordFieldReturn(at: insn.address, type: returnTypeName) {
                noteExit(.normal(field))
            } else if function.objcMethod == nil, isReturn(insn), returnsDirectly,
                      normalReturnIsProven(at: insn.address),
                      let string = swiftStringReturn(at: insn.address) {
                noteExit(.normal(string.rendered))
            } else if function.objcMethod == nil, isReturn(insn), returnsDirectly,
                      normalReturnIsProven(at: insn.address), let returnTypeName,
                      case .immediate(let x0)? = analysis.exitValues[insn.address].map(sanitizeValue),
                      let caseName = payloadEnumIndex.caseName(
                        ofEnum: returnTypeName, x0: x0,
                        x1: analysis.exitYieldValues[insn.address].map(sanitizeValue).flatMap {
                            if case .immediate(let value) = $0 { value } else { nil }
                        }) {
                // Not a proven single-register type, but a payload enum returned
                // in x0/x1 is named by its exact byte pattern over both registers
                // (`PayloadEnumCaseIndex`), which proves its own layout. Nothing
                // else about x0 is read here. Only where a case is named:
                // taken for any constant x0, this ended the chain, and an
                // async function's `return 17` below never ran.
                noteExit(.normal("\(returnTypeName).\(caseName)"))
            } else if let unproven = unprovenResults[insn.address],
                      unproven.calls.allSatisfy({ boundResultSites[$0] != nil }) {
                // No signature and no caller says whether x0 is a result, so
                // it is shown as what x0 holds, never as the returned value
                // (`unprovenResults`, above, for what qualifies).
                noteExit(.unprovenResult(renderReturnValue(unproven.value, before: insn.address)))
            } else if asyncReturns.contains(insn.address), normalReturnIsProven(at: insn.address), let returnRegister = asyncReturnRegister {
                let rawExit = returnRegister == .floating
                    ? analysis.exitFloatValues[insn.address]
                    : analysis.exitValues[insn.address]
                if let rawExit {
                    let exit = sanitizeValue(rawExit)
                    if exit != .unknown {
                        noteExit(.normal(renderReturnValue(exit, before: insn.address)))
                    }
                }
            }

            // An x8-indirect function's return: the stores through the incoming
            // x8 that reach this `ret` on every path, rendered as the whole
            // callee result the buffer was filled with, or field by field when
            // they cover the result type's complete layout. Anything less
            // (an escaped pointer, a field missing on one path, a type with no
            // layout) prints nothing, and the structurer's `return ?` stands.
            if function.objcMethod == nil, insn.controlFlow == .return, !returnsDirectly,
               normalReturnIsProven(at: insn.address), let indirect = indirectReturn(at: insn.address) {
                noteExit(.normal(indirect.rendered))
            }

            // A suspension point. An executor hop names the executor only when
            // both operands prove it; an awaited call is marked for the pseudo
            // renderer, with the name its result gets when that is provable.
            if let suspension = asyncSuspensions[insn.address] {
                switch suspension {
                case .executorHop:
                    let executor: String = {
                        guard let values = sites[insn.address]?.arguments, values.count >= 3 else { return "?" }
                        if values[1] == .immediate(0), values[2] == .immediate(0) { return "generic" }
                        if case .callResult(let site) = values[1], values[2] == .callResult(site),
                           calleeByAddress[site] == "swift_task_getMainExecutor" {
                            return "MainActor"
                        }
                        return "?"
                    }()
                    noteStatement(.executorHop(executor))
                case .awaitedCall(let binding):
                    facts.awaitBinding = binding ?? ""
                    sourceNotes.append("await=\(binding ?? "")")
                }
            }

            // A `br` through a register that no jump table, tracer target or
            // async return explains: control leaves for an unknown place (a
            // tail call through a pointer, an awaited closure or witness, or a
            // jump table not recovered). Without a statement the path simply
            // ended: an `await` through a closure vanished, and a function
            // whose only call was `br x1` read as a leaf.
            if insn.controlFlow == .branch, insn.branchTarget == nil, callee == nil,
               function.switchTargets[insn.address] == nil,
               !asyncReturns.contains(insn.address) {
                // The tracer may have proven the register (`br x2` through a
                // function-pointer argument renders `indirect_jump(arg2)`).
                // A load from a slot the program can rewrite is not its
                // initial bind: `indirect_jump(puts)` named the callee that
                // `indirectCallTarget` declines.
                let target = analysis.indirectControlFlowTargets[insn.address]
                    .map { value -> AbstractValue in
                        if case .loaded(let slot) = value, !resolver.holdsFixedPointer(at: slot) { return .unknown }
                        return value
                    }
                    .map(sanitizeValue).map { renderValue($0, depth: 0) } ?? "?"
                facts.indirectJumpTarget = target
                sourceNotes.append(DisassembledFunction.indirectJumpNote + target)
            }

            if let target = functionValueTarget(at: insn) {
                let text = renderValue(target, depth: 0)
                facts.functionValueTarget = text
                sourceNotes.append(DisassembledFunction.functionValueNote + text)
            }

            // A `_modify` accessor's ramp yields `&self.field` (the mutable
            // storage) in x1. Surfacing it completes the get/set/modify trio and
            // replaces the misleading "pure computation" blank. Rendered ONLY when
            // the body-derived field (x1 at the yield) agrees with the accessor's
            // own property name; a mismatch means the field map is not to be
            // trusted here, so decline rather than name the wrong storage.
            if let modifyProperty, insn.controlFlow == .return,
               let rawYield = analysis.exitYieldValues[insn.address] {
                let offset: Int? = switch rawYield {
                case .selfField(let o): o
                case .selfPointer: 0
                default: nil
                }
                if let offset, let field = fieldInfo(at: offset, bytes: 1),
                   field.names == [modifyProperty] {
                    noteStatement(.yield("&\(fieldPath(modifyProperty))"))
                }
            }

            // A flags-based conditional branch whose comparison the value tracer
            // reconstructed with real operands — baked as a `cond:` note the
            // structurer prefers over its raw-register text back-substitution.
            // Only clean comparisons are baked: a call-result operand is left to
            // the structurer's text path, which inlines the send (`[x isKind…]`)
            // more readably than `([x isKind…] != 0)`.
            if insn.controlFlow == .conditionalBranch,
               let raw = analysis.branchConditions[insn.address] {
                let condition = sanitizeValue(raw)
                var callResults = Set<UInt64>()
                collectCallResults(in: condition, into: &callResults)
                // A test of a call's error is the exception: baked, it
                // names whose error it is (`error2 != nil`) where the text
                // path can only say `error`.
                if condition != .unknown, callResults.isEmpty,
                   !Self.isTruthinessTest(condition) || Self.isCallErrorTest(condition) {
                    let rendered = renderValue(condition, depth: 0)
                    facts.condition = rendered
                    sourceNotes.append("cond: \(rendered)")
                }
            }
            // Proven loop induction body updates (`total += i` | `i += 1`) on the
            // loop header's branch — the structurer emits them on its back-edge.
            // Joined with `|` (no update contains one).
            if let ordered = analysis.loopUpdates[insn.address], !ordered.isEmpty {
                facts.loopUpdates = ordered
                sourceNotes.append("loop-update: \(ordered.joined(separator: " | "))")
            }
            if let bindings = analysis.loopInitializations[insn.address], !bindings.isEmpty {
                let declarations = bindings.map(Self.loopDeclaration)
                facts.loopInitializations = declarations
                sourceNotes.append("loop-init: \(declarations.joined(separator: " | "))")
            }
            if let bindings = analysis.loopEntryDeclarations[insn.address], !bindings.isEmpty {
                let declarations = bindings.map(Self.loopDeclaration)
                facts.loopEntryDeclarations = declarations
                sourceNotes.append("loop-entry: \(declarations.joined(separator: " | "))")
            }

            if directObjCSites.contains(insn.address) {
                facts.isDirectObjCMethod = true
                sourceNotes.append(DisassembledFunction.directObjCMethodNote)
            }

            if insn.controlFlow == .branch, let callee,
               let site = sites[insn.address],
               let helper = objcHelperStatement(callee: callee, site: site) {
                noteStatement(.assignment(helper))
            }

            // A vtable dispatch to one of `self`'s own setters is the assignment
            // it performs — `self.prop = value` — where the new value is the
            // call's first argument. Getters aren't baked here: their result is
            // consumed inline (rendered as `self.prop` where it's used), so a
            // statement note would duplicate them.
            // The value is the setter's parameter as its type travels: one
            // integer register, one floating-point register, or a String's
            // two words. Read as the first integer register alone, `label =
            // ""` (0, 0xe000000000000000) rendered `self.label = 0`.
            if let callee, let access = selfAccessors[callee], !access.isGetter,
               let site = sites[insn.address],
               let type = callee.range(of: " : ").map({ String(callee[$0.upperBound...]) }) {
                var rendered: String?
                switch SwiftLowering.of(type, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
                case .oneInteger:
                    rendered = site.arguments.first.map { renderValue(sanitizeValue($0), depth: 0) }
                case .oneFloat:
                    // A constant is the float its bits spell, at the type's width.
                    let bits = ["Swift.Float", "Swift.Float32"].contains(type) ? 32 : type == "Swift.Float16" ? 16 : 64
                    rendered = site.floatArguments.first.map { value in
                        let value = sanitizeValue(value)
                        return renderValue(ValueTracer.floatOperand(value, bits: bits), depth: 0)
                    }
                default:
                    if Self.twoWordStringTypes.contains(type), site.arguments.count >= 2 {
                        let (low, high) = (site.arguments[0], site.arguments[1])
                        rendered = swiftStringLiteral(low, high)
                            ?? stringCallResult(low, high).map { renderValue(.callResult($0), depth: 0) }
                            ?? selfStringField(low, high)
                    }
                }
                if let rendered, rendered != "?" {
                    noteStatement(.assignment("self.\(access.property) = \(rendered)"))
                }
            }

            if analysis.callSites[insn.address]?.adoptsObjCSuperResult == true,
               let callee,
               let values = argumentsByAddress[insn.address] {
                noteStatement(.selfInitialization(callExpression(callee: callee, values: values)))
            }

            // What x0 is after a call that returns a one-field struct, for
            // the structurer, which reads a tested x0 as the call before it.
            if insn.controlFlow == .call, let callee,
               case .integerField(let path) = Self.callResultBank(
                of: callee, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex,
                fieldMaps: typeFieldMaps, cache: callResultBanks) {
                facts.resultField = path
            }

            // The one place a call bound for its field reads is spelled out.
            // It is the call, so it names `self` as the statement would.
            if insn.controlFlow == .call, let name = boundResultSites[insn.address], let callee {
                let expression: String
                if reusedResultSites.contains(insn.address) {
                    // As each use would have spelled it (`? as? Dog`, a send).
                    definingSite = insn.address
                    expression = renderValue(.callResult(insn.address), depth: 0)
                    definingSite = nil
                } else {
                    expression = callExpression(
                        callee: callee, values: argumentsByAddress[insn.address] ?? [], site: insn.address,
                        selfText: selfValueBySite[insn.address].map { renderValue($0, depth: 0) })
                }
                let bound = Instruction.Binding(name: name, expression: expression)
                facts.binding = bound
                sourceNotes.append(bound.statement)
            }

            // Unknown facts do not mean the source result is absent. Keep the
            // exit visible even when there were no usable tracer facts at all.
            let valueContract = provenMachineValueReturn
                || (throwsSignature?.isThrowing == true && signatureReturnsValue && normalReturnIsProven(at: insn.address))
                || (asyncReturns.contains(insn.address) && signatureReturnsValue)
            if isReturn(insn), valueContract, normalReturnIsProven(at: insn.address), !throwExits.contains(insn.address),
               !mergedThrowEnds.contains(insn.address), !notedReturnOrThrow, !yields {
                noteExit(.normal("?"))
            }

            if isReturn(insn), let forwarded = throwingForward(at: insn.address) {
                noteExit(.forwarded(forwarded))
            }
            if isReturn(insn), throwsSignature?.isThrowing == true,
               !normalReturnIsProven(at: insn.address), !throwExits.contains(insn.address),
               !mergedThrowExits.contains(insn.address), !notedThrow, !notedForward {
                noteExit(.unclassified)
            }
            // A proven normal exit with no result to print still says so: with
            // no note, a renderer cannot tell it from an exit never classified.
            if isReturn(insn), throwsSignature?.isThrowing == true,
               normalReturnIsProven(at: insn.address), !throwExits.contains(insn.address),
               !mergedThrowExits.contains(insn.address), !notedReturnOrThrow, !yields {
                noteExit(.normal(nil))
            }
            facts.exit = Instruction.Exit.carried(from: exits)
            facts.statement = statements.first

            if Probe.isActive, isReturn(insn) || scalarTailReturns.contains(insn.address) {
                let renderedReturn = exits.lazy.compactMap { exit -> String? in
                    if case .normal(let value?) = exit { "return \(value)" } else { nil }
                }.first
                let returnsValue = signatureReturnsValue
                let status = scalarTailReturns.contains(insn.address) ? "tail-call"
                    : throwExits.contains(insn.address) ? "throw"
                    : notedForward ? "forwarded"
                    : renderedReturn == "return ?" ? "unknown"
                    : renderedReturn != nil ? (completeReturnRendering[insn.address] == false ? "partial" : "recovered")
                    : !returnsValue ? (DisassembledFunction.signatureKnown(displayName: function.analysisDisplayName,
                                          objcSignature: function.objcMethod?.signature) ? "void" : "no-signature")
                    : "unsupported-layout-or-value"
                Probe.record(.returnOutcome, at: insn.address, ["status": .label(status),
                    "type": .name(returnTypeName ?? function.objcMethod?.signature ?? "unknown"),
                    "path": returnPath(at: insn.address)])
                if status == "recovered", let renderedReturn {
                    let register = asyncReturns.contains(insn.address) ? asyncReturnRegister
                        : functionReturnRegister
                    let value: AbstractValue = if isObjCNonVoid {
                        analysis.exitValues[insn.address].map(sanitizeValue) ?? .unknown
                    } else if returnsDirectly, let register {
                        (register == .floating ? analysis.exitFloatValues : analysis.exitValues)[insn.address]
                            .map(sanitizeValue) ?? .unknown
                    } else { .unknown }
                    Probe.record(.returnValue, at: insn.address, ["value": .abstractValue(value),
                        "register": .label(register == .floating ? "v0" : register != nil || isObjCNonVoid ? "x0" : "indirect-or-aggregate"),
                        "type": .name(returnTypeName ?? "unknown"), "rendered": .name(renderedReturn),
                        "path": returnPath(at: insn.address)])
                }
            }

            // A proven async return is the function's `ret`; the structurer and
            // the CFG read it as one. Its nil-target BR and RET have the
            // same block boundary and no successors, so the retained graph
            // remains valid while every view reads these final instructions.
            let flow: ControlFlow? = asyncReturns.contains(insn.address) ? .return : insn.controlFlow
            let untouched = Instruction(
                address: insn.address, text: insn.text, annotation: insn.annotation,
                controlFlow: flow, branchTarget: insn.branchTarget,
                callArguments: insn.callArguments, callSelf: insn.callSelf,
                resultConsumed: insn.resultConsumed, sourceType: insn.sourceType, detail: insn.detail,
                callee: .kept(insn.callee), facts: insn.facts
            )
            guard let site = sites[insn.address] else {
                guard !sourceNotes.isEmpty || consumedCallResults.contains(insn.address) else { return untouched }
                let merged = ([insn.annotation] + sourceNotes).compactMap { $0 }.joined(separator: "  ")
                return Instruction(
                    address: insn.address, text: insn.text, annotation: merged,
                    controlFlow: flow, branchTarget: insn.branchTarget,
                    callArguments: insn.callArguments, callSelf: insn.callSelf,
                    resultConsumed: consumedCallResults.contains(insn.address),
                    sourceType: sourceType, detail: insn.detail, callee: .kept(insn.callee), facts: facts
                )
            }

            let selfText = selfValueBySite[insn.address].map { renderValue($0, depth: 0) }

            let rendered: [String] = (argumentsByAddress[insn.address]).map { values in
                // Clamp a fixed-ABI callee's arguments to its real arity before
                // rendering the top-level statement, so a stale live register does
                // not surface as a fabricated trailing argument (`abort([? x])`).
                let clamped = callee.map { normalizedArguments(callee: $0, values: values, at: insn.address) } ?? values
                return renderArguments(clamped, depth: 0, site: insn.address)
            } ?? []
            guard !rendered.isEmpty || selfText != nil || !sourceNotes.isEmpty
                    || consumedCallResults.contains(insn.address)
            else { return untouched }

            var notes = sourceNotes
            if let selfText { notes.append("self=\(selfText)") }
            if !rendered.isEmpty { notes.append("args(" + rendered.joined(separator: ", ") + ")") }
            let merged = ([insn.annotation] + notes).compactMap { $0 }.joined(separator: "  ")
            return Instruction(
                address: insn.address, text: insn.text, annotation: merged,
                controlFlow: flow, branchTarget: insn.branchTarget,
                callArguments: rendered.isEmpty ? nil : rendered,
                callSelf: selfText, resultConsumed: consumedCallResults.contains(insn.address),
                sourceType: sourceType, detail: insn.detail,
                calleeDisplayName: callee.map { demangleCache.presentation(of: $0) },
                callee: .kept(insn.callee), facts: facts
            )
        }
        return function.replacingInstructions(instructions).retainingCFG(cfg)
    }

    /// The `memN[...] = value` statements of a function the full enrichment
    /// skips (no calls, no other facts), by store address, with each plain
    /// store's level recorded. With no calls there is no call result to
    /// spell: a value is a constant, an argument, an address or, unproven,
    /// the instruction's register.
    static func leafMemoryWrites(_ function: DisassembledFunction, analysis: FunctionAnalysis) -> [UInt64: String] {
        func rendered(_ value: AbstractValue, register: String?) -> String {
            switch value {
            case .immediate(let bits): renderImmediate(bits)
            case .argument(let index): "arg\(index)"
            case .address(let address): "0x" + String(address, radix: 16)
            case .indirectResultPointer: "&result"
            default: register ?? "?"
            }
        }
        var statements: [UInt64: String] = [:]
        for insn in function.instructions {
            guard let detail = insn.detail, ValueTracer.plainStoreIDs.contains(detail.id.rawValue) else { continue }
            let level: String
            if let write = analysis.memoryWrites[insn.address] {
                // A result write leaves an indirect-result exit fact, which
                // takes the function down the full enrichment instead.
                level = write.kind != "address" ? write.kind : write.indexed ? "unresolved" : "address"
                if level == "address" {
                    var base = rendered(write.base, register: write.baseRegister)
                    if let register = write.indexRegister {
                        let index = rendered(write.index, register: register)
                        base += write.indexShift == 0 ? " + \(index)" : " + (\(index) << \(write.indexShift))"
                    }
                    statements[insn.address] = zip(write.values, write.valueRegisters).enumerated().map { index, pair in
                        let offset = write.displacement + Int64(index * write.bytes)
                        let address = offset == 0 ? base
                            : offset > 0 ? "\(base) + 0x\(String(offset, radix: 16))" : "\(base) - 0x\(String(-offset, radix: 16))"
                        return "mem\(write.bytes * 8)[\(address)] = \(rendered(pair.0, register: pair.1))"
                    }.joined(separator: "; ")
                }
            } else {
                level = "unanalysed"
            }
            Probe.record(.memoryWrite, at: insn.address, ["level": .label(level)])
        }
        return statements
    }

    /// The statement a field write makes. A tuple of Swift fields
    /// (`(self.a, self.b) = …`) is one as well as Objective-C's: it was only
    /// noted, so `FieldPQ.set`'s `stp x0, x1, [x20]` printed nothing.
    static func fieldWriteStatement(_ write: String) -> Instruction.Statement {
        .assignment(write)
    }

    /// `adrp x8, 12 ; 0x10000c000` (llvm-objdump) or `adrp x8, 0x10000c000`
    /// (Capstone) → ("x8", 0x10000c000). objdump keeps the resolved page in a
    /// trailing comment; Capstone puts it straight in the operand.
    private func parseAdrp(_ text: String) -> (register: String, page: UInt64)? {
        let fields = text.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard fields.first == "adrp", fields.count >= 2 else { return nil }
        let register = fields[1].trimmingCharacters(in: CharacterSet(charactersIn: ", "))
        if let hashIndex = text.range(of: "; 0x")?.upperBound {
            let hex = text[hashIndex...].prefix { $0.isHexDigit }
            if let page = UInt64(hex, radix: 16) { return (register, page) }
        }
        if fields.count >= 3 {
            let operand = fields[2].trimmingCharacters(in: CharacterSet(charactersIn: "#, "))
            if operand.hasPrefix("0x"), let page = UInt64(operand.dropFirst(2), radix: 16) {
                return (register, page)
            }
        }
        return nil
    }

    /// For `add xN, xB, #0x170` or `ldr xT, [xB, #0x170]`, return (base xB, 0x170).
    private func parsePageOffset(_ text: String) -> (base: String, offset: UInt64)? {
        let fields = text.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard let mnemonic = fields.first else { return nil }
        func immediate(_ token: Substring) -> UInt64? {
            let cleaned = token.trimmingCharacters(in: CharacterSet(charactersIn: "#[],"))
            guard cleaned.hasPrefix("0x"), let value = UInt64(cleaned.dropFirst(2), radix: 16) else { return nil }
            return value
        }
        func register(_ token: Substring) -> String {
            String(token).trimmingCharacters(in: CharacterSet(charactersIn: "[],"))
        }
        if mnemonic == "add", fields.count >= 4 {
            guard let offset = immediate(fields[3]) else { return nil }
            return (register(fields[2]), offset)
        }
        if mnemonic.hasPrefix("ldr") || mnemonic.hasPrefix("ldur"), fields.count >= 4 {
            // ldr xT, [xB, #imm]  → fields: ["ldr", "xT,", "[xB,", "#imm]"]
            guard let offset = immediate(fields[3]) else { return nil }
            return (register(fields[2]), offset)
        }
        return nil
    }

    /// The instruction's first operand register (its destination for the ops we
    /// track), e.g. `add x0, …` → "x0". Used only for page invalidation.
    private func firstRegister(_ text: String) -> String? {
        let fields = text.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard fields.count >= 2 else { return nil }
        var token = String(fields[1]).trimmingCharacters(in: CharacterSet(charactersIn: "[],"))
        guard let first = token.first, first == "x" || first == "w" else { return nil }
        // Normalize the 32-bit view (w0) to its 64-bit register (x0); a w-write
        // still clobbers the full register that held the adrp page.
        if first == "w" { token = "x" + token.dropFirst() }
        return token
    }

    // MARK: - objdump parsing

    /// Parse objdump output into a flat instruction list plus a map from each
    /// labeled function's start address to its raw label.
    private func parseObjdump(_ output: String) -> ([Instruction], [UInt64: String]) {
        var instructions: [Instruction] = []
        var labelByAddress: [UInt64: String] = [:]
        var pendingLabel: String?
        // objdump opens with the file's path and a colon, the shape of a
        // label. In an image whose first function has no symbol it named
        // that function: `disasm /usr/bin/true` titled it `/usr/bin/true`.
        // Labels count only inside a section's listing.
        var inSection = false

        for rawLine in output.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            if line.hasSuffix(") section") {
                inSection = true
                continue
            }
            if let (address, text) = parseInstruction(line) {
                if let label = pendingLabel {
                    labelByAddress[address] = label
                    pendingLabel = nil
                }
                instructions.append(
                    Instruction(address: address, text: text, annotation: annotate(text))
                )
            } else if inSection, let label = parseLabel(line) {
                pendingLabel = label
            }
        }
        return (instructions, labelByAddress)
    }

    /// Matches `100000e58:\tstp x29, x30, …` → (0x100000e58, "stp …").
    ///
    /// The address column is **right-aligned**, so it carries leading whitespace
    /// whenever the binary's `__text` addresses are shorter than objdump's widest
    /// one: an executable linked at `0x100000000` prints `100000e58:` flush left,
    /// but a dylib based near zero prints `     b60:`. Trimming is therefore
    /// mandatory, not cosmetic — without it every instruction line in such a
    /// binary fails the hex test, `parsed` comes back empty, and the unfiltered
    /// path reports "No functions matched" on a binary that disassembles fine
    /// under `--function`.
    private func parseInstruction(_ line: String) -> (UInt64, String)? {
        guard let colon = line.firstIndex(of: ":") else { return nil }
        let addrPart = line[line.startIndex..<colon].drop(while: { $0 == " " })
        guard !addrPart.isEmpty,
              addrPart.allSatisfy({ $0.isHexDigit }),
              let address = UInt64(addrPart, radix: 16)
        else { return nil }
        let rest = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        guard !rest.isEmpty else { return nil }
        return (address, rest)
    }

    /// Matches a function label line such as `_main:` or `_$s6sample3runyyF:`.
    private func parseLabel(_ line: String) -> String? {
        guard line.hasSuffix(":"),
              let first = line.first,
              !first.isWhitespace
        else { return nil }
        let name = String(line.dropLast())
        guard !name.contains(" "), !name.contains("(") else { return nil }
        return name
    }

    // MARK: - Demangling / annotation

    /// Demangle a Swift mangled symbol token to a readable name.
    func demangle(_ token: String) -> String? {
        var s = token
        if s.hasPrefix("_$s") || s.hasPrefix("_$S") || s.hasPrefix("_$e") {
            s.removeFirst()
        }
        // Fast-path reject before the cache: `annotate` calls this on every
        // operand token, most of which are not Swift-mangled at all.
        guard s.hasPrefix("$s") || s.hasPrefix("$S") || s.hasPrefix("$e") || s.hasPrefix("_T") else {
            return nil
        }
        // Memoized on the normalized symbol `s`. The same symbol is demangled
        // repeatedly across one run — a definition's own label, the names given
        // to calls that target it, xref edges — measured at ~2.5x redundancy on
        // the fixtures and higher on frameworks. Demangling is a pure function of
        // (symbol, preset), so the cache cannot change output; it is scoped to
        // this `Disassembler` instance, i.e. one run.
        return demangleCache.value(for: s) { s in
            // Sync context → the sync `print` overload is selected (no await).
            guard let node = try? demangleAsNode(s) else { return nil }
            demangleCache.rememberNominalTypes(from: node, options: .default)
            let printed = node.print(using: .default)
            if preset != .default {
                demangleCache.rememberPresentation(node.print(using: preset.options), for: printed)
            }
            return printed.isEmpty ? nil : printed
        }
    }

    /// The address a `-f 0x…` filter names, or nil for a name filter.
    static func filterAddress(_ filter: String) -> UInt64? {
        let text = filter.lowercased()
        guard text.hasPrefix("0x"), text.count > 2 else { return nil }
        return UInt64(text.dropFirst(2), radix: 16)
    }

    private func matchesName(_ semantic: String, needle: String) -> Bool {
        semantic.lowercased().contains(needle)
            || demangleCache.presentation(of: semantic).lowercased().contains(needle)
    }

    /// First Swift mangled token in an instruction's operands, demangled.
    private func annotate(_ text: String) -> String? {
        for token in text.split(whereSeparator: { " ,\t".contains($0) }) {
            if let demangled = demangle(String(token)) {
                return demangled
            }
        }
        return nil
    }
}
