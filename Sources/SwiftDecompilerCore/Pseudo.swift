import Foundation

/// A first-cut pseudocode view: each function rendered as its sequence of
/// recovered calls and named field writes, with low-level ARC/runtime
/// bookkeeping hidden. Not a structured decompiler — it surfaces the useful
/// statements that the CFG + value-tracking already recover.
public extension DisassembledFunction {
    /// A throwing function's exit not proven to be a return or a throw.
    static let unresolvedSwiftExitNote = "swift-exit=unknown"
    static let unresolvedSwiftExitStatement = "machine_return() /* unresolved Swift success/error exit */"
    /// A throwing function's exit proven normal that has no value to print.
    static let normalSwiftExitNote = "swift-exit=normal"

    func renderPseudo(hideRuntime: Bool = true) -> String {
        Probe.inFunction(startAddress, displayName) {
            Probe.timed(.renderTime) {
                let output = renderPseudoBody(hideRuntime: hideRuntime)
                Probe.rendered(output, of: self, view: "pseudo")
                return output
            }
        }
    }

    /// A conditional branch out of the function, which the caller checks:
    /// the condition it is taken on (`?` when the tracer baked none) and
    /// what the taken path does. To a named function that is a tail call,
    /// whose arguments are not laid out at a conditional branch and so are
    /// unknown, not none. To an address with no name it is a jump there.
    /// The name is the typed fact, never the annotation: an unnamed target
    /// has only a `cond:` note, which is no name.
    static func conditionalExit(of insn: Instruction) -> (condition: String, call: String?, jump: String)? {
        guard insn.controlFlow == .conditionalBranch, let target = insn.branchTarget else { return nil }
        let condition = insn.condition.map(ControlFlowStructure.unwrapOuterParentheses) ?? "?"
        let call = insn.callee.map { "\(strippedCallee(insn.calleeDisplayName ?? $0))(…)" }
        return (condition, call, "goto 0x\(String(target, radix: 16))")
    }

    /// What the flat view says after a tail call in a function with no
    /// signature, as the structured view does (`exitAfterTailCall`): a
    /// caller that reads the result proves one (`return ?`); otherwise x0
    /// may be a result when nothing declares the callee returns none.
    /// A function with a signature that returns a value says `return ?`
    /// where the call is not proven its return. Nil for anything that is
    /// not a branch to a named callee.
    private func exitAfterTailCall(_ insn: Instruction) -> String? {
        guard insn.controlFlow == .branch || insn.controlFlow == .conditionalBranch, let callee = insn.callee
        else { return nil }
        // A coroutine ramp's exit is its yield, and a ramp that leaves by
        // a branch yields through it: an -Osize `modify` whose epilogue
        // was outlined ended `OUTLINED_FUNCTION_12()` and read as an
        // accessor that never yields. The structured view says the same
        // after a tail call in a body of several blocks.
        if insn.exit == nil, Disassembler.isCoroutineRamp(self) { return "yield ?" }
        guard Self.signatureKnown(displayName: analysisDisplayName, objcSignature: objcMethod?.signature) else {
            if callerProvenResult { return "return ?" }
            return ControlFlowStructure.resultMayBeAValue(callee, bodyWritesResult: insn.facts.tailCalleeWritesResult)
                ? ControlFlowStructure.tailCallReturn : nil
        }
        return signatureReturnsThroughUnprovenTailCall(insn) ? "return ?" : nil
    }

    /// A tail call nothing proved to be the function's return, in a function
    /// whose signature returns a value: `init() -> Store` ending in `b
    /// initializer` printed the call alone, which reads as a call whose
    /// result is dropped and a function that returns nothing. The structured
    /// view says `return ?` after one in a body of several blocks
    /// (`valuelessReturn`); this is the same answer for the flat view and a
    /// body of one block. It declines where that rule does: a throwing or
    /// error-catching function, an async one, and a branch whose exit
    /// enrichment already recovered.
    private func signatureReturnsThroughUnprovenTailCall(_ insn: Instruction) -> Bool {
        guard insn.exit == nil,
              Self.signatureReturnsValue(displayName: analysisDisplayName, objcSignature: objcMethod?.signature)
        else { return false }
        let signature = Self.splitSignature(analysisDisplayName)
        // An async function's branch out is a suspension, a hop or its
        // return to the continuation, each rendered as what it is.
        if asyncFunclet != nil || signature?.isAsync == true { return false }
        // A function that only catches a callee's error still returns its
        // value on every path: only its own `throws` makes an exit valueless.
        return !(signatureThrows || signature?.isThrowing == true)
    }

    private func renderPseudoBody(hideRuntime: Bool) -> String {
        var lines = ["\(displayName) {"] + foldedSymbolNote(indent: "    ")
        if let objcMethod { lines.append("    // \(objcMethod.signature)") }
        lines += headerNoteLines().map { "    \($0)" }
        // First under the header, in both views.
        if let line = unexplainedStoreLine() { lines.insert("    \(line)", at: 1) }
        if let line = analysisAbandonedLine() { lines.insert("    \(line)", at: 1) }
        var statements: [String] = []
        var declarations: [Int: String] = [:]   // statement index -> declared name
        var hiddenCalls = 0
        let strandedReturns = strandedUnknownReturnAddresses()
        for (index, insn) in instructions.enumerated() {
            var recovered = Self.pseudoStatement(of: insn, hideRuntime: hideRuntime)
            // A tail call that ends a path: a body of one block is rendered
            // here in both views, and `ext(…)` alone read as a call whose
            // result is dropped.
            if let statement = recovered, let exit = exitAfterTailCall(insn) { recovered = statement + "\n" + exit }
            // The same tail call where a rule hides the callee (`b
            // swift_unknownObjectRetain`): the call has no line, and the
            // function still returns a value there.
            let hidden = hideRuntime && recovered == nil && Self.isHiddenCall(insn)
            if hidden, insn.controlFlow == .branch, signatureReturnsThroughUnprovenTailCall(insn) {
                recovered = "return ?"
            }
            // A conditional branch out of the function: the call its taken
            // path makes, which the flat view otherwise has no line for.
            if let target = insn.branchTarget,
               !(startAddress ... (instructions.last?.address ?? startAddress)).contains(target),
               let out = Self.conditionalExit(of: insn) {
                let taken = out.call.map { [$0, exitAfterTailCall(insn) ?? "return"] } ?? [out.jump]
                recovered = (["if (\(out.condition)) {"] + taken.map { "    " + $0 } + ["}"]).joined(separator: "\n")
            }
            if hidden { hiddenCalls += 1 }
            // For the audit only: nothing below reads it.
            if Probe.isActive, let disposition = Self.callDisposition(of: insn, hideRuntime: hideRuntime) {
                if let rule = disposition.rule {
                    Probe.record(.renderedCall, at: insn.address,
                                 ["disposition": .label(disposition.label), "rule": .label(rule)])
                } else {
                    Probe.record(.renderedCall, at: insn.address, ["disposition": .label(disposition.label)])
                }
            }
            let fallback: String? = if insn.controlFlow != .return { nil }
                else if signatureThrows { Self.unresolvedSwiftExitStatement }
                else if hasProvenMachineValueReturn { "return ?" }
                else if strandedReturns.contains(insn.address) { ControlFlowStructure.tailCallReturn }
                else { nil }
            if let statement = recovered ?? fallback {
                statements += statement.components(separatedBy: "\n")
            }
            // A test whose error edge is a throw: the flat view has no edge
            // to print it on, and lists it where the test is.
            if insn.facts.errorEdge != nil { statements.append("throw ?") }
            // The flat view lists what follows a call that never returns
            // straight after it, as if it ran next. A trap there says it
            // already.
            if recovered != nil, insn.facts.neverReturns, index + 1 < instructions.count,
               !instructions[index + 1].isTrap {
                statements.append(ControlFlowStructure.noFallThrough)
            }
            // A loop's counters, declared before the loop is entered: the
            // flat view has no loop to declare them at, and read them
            // undeclared (`sink(i)`).
            for declaration in insn.loopEntryDeclarations {
                declarations[statements.count] = Self.declaredName(declaration)
                statements.append(declaration)
            }
        }
        // A declaration nothing after it reads is a loop the flat view does
        // not show: kept, it is noise, and a leaf read as if it had
        // statements. A word match that is not a read (inside a literal)
        // keeps a declaration that is still true.
        if !declarations.isEmpty {
            statements = statements.indices.compactMap { index in
                guard let name = declarations[index] else { return statements[index] }
                let read = statements[(index + 1)...].indices.contains { later in
                    declarations[later] == nil && Self.readsWord(name, in: statements[later])
                }
                return read ? statements[index] : nil
            }
        }
        if hideRuntime { statements = Self.foldSwiftIdioms(statements) }
        let entryBindings = (instructions.first?.facts.entrySnapshotBindings ?? []).filter { binding in
            statements.contains { Self.readsWord(binding.name, in: $0) }
        }
        statements.insert(contentsOf: entryBindings.map(\.statement), at: 0)
        if instructions.isEmpty {
            lines.append("    \(Self.noDecodedInstructionNote)")
        } else if statements.isEmpty {
            let onlyReturns = instructions.count == 1 && instructions[0].controlFlow == .return
            lines.append("    \(onlyReturns ? Self.onlyReturnNote : Self.noStatementNote(instructions: instructions.count, hiddenCalls: hiddenCalls))")
        } else {
            for statement in statements { lines.append("    \(statement)") }
        }
        if let fallThroughNote { lines.append("    \(fallThroughNote)") }
        if endsInACall { lines.append("    \(ControlFlowStructure.noFallThrough)") }
        lines.append("}")
        return lines.joined(separator: "\n")
    }

    /// The span's last instruction is a call (`bl fail`, an initializer
    /// that only calls one that traps): the callee did not return here, or
    /// control would run into the next function. Nothing proves a return,
    /// and without a line the body read as one that ends by returning. The
    /// structured view says the same at such a block (`sinkTerminator`).
    var endsInACall: Bool {
        instructions.last?.controlFlow == .call
    }

    /// What the views do with a call or a jump out of the function.
    enum CallDisposition: Equatable, Sendable {
        /// It has a statement of its own.
        case rendered
        /// It has a statement that says its target is not known.
        case unresolved
        /// Another statement stands for it, by the named rule.
        case folded(CallFold)
        /// No statement, by the named rule.
        case hidden(CallHidingRule)

        var label: String {
            switch self {
            case .rendered: "rendered"
            case .unresolved: "unresolved"
            case .folded: "folded"
            case .hidden: "hidden"
            }
        }

        var rule: String? {
            switch self {
            case .rendered, .unresolved: nil
            case .folded(let fold): fold.rawValue
            case .hidden(let rule): rule.rawValue
            }
        }
    }

    enum CallFold: String, Sendable {
        /// The exit statement is the tail call: `return f(x)`.
        case exit
        /// A statement noted at the call describes it (a field write, a
        /// yield, an executor hop).
        case statement
        /// The result is printed where it is used.
        case resultConsumed = "result-consumed"
    }

    /// Why a named call has no statement. The reference-counting rules
    /// are told apart because hiding each rests on a different claim.
    enum CallHidingRule: String, Sendable {
        case referenceCount = "reference-count"
        case autorelease
        case exclusivity
        case uniquenessCheck = "uniqueness-check"
        case taskAllocation = "task-allocation"
        case stackProbe = "stack-probe"
        case genericPlumbing = "generic-plumbing"
    }

    /// The disposition of a call boundary, or nil where `insn` is none: a
    /// branch inside the function, or anything that is no transfer.
    /// It mirrors `pseudoStatement`, and a test holds the two together on
    /// every fixture.
    static func callDisposition(of insn: Instruction, hideRuntime: Bool = true) -> CallDisposition? {
        guard insn.controlFlow == .call || insn.controlFlow == .branch, !insn.isTrap else { return nil }
        let callee = calleeName(of: insn)
        // A branch with no callee and no register target stays inside the
        // function.
        if callee == nil, insn.controlFlow == .branch, insn.indirectJumpTarget == nil { return nil }
        if insn.exit != nil { return insn.callBeforeReturn != nil ? .rendered : .folded(.exit) }
        if insn.statement != nil { return .folded(.statement) }
        if insn.binding != nil { return .rendered }
        guard let callee else {
            if insn.controlFlow == .branch {
                return insn.awaitBinding == nil && insn.indirectJumpTarget == "?" ? .unresolved : .rendered
            }
            let known = insn.branchTarget != nil || insn.functionValueTarget != nil || insn.virtualCallTarget != nil
                || insn.blockInvokeTarget != nil || insn.coroutineCompletion != nil || insn.coroutineResume != nil
            return known ? .rendered : .unresolved
        }
        if insn.resultConsumed { return .folded(.resultConsumed) }
        guard hideRuntime else { return .rendered }
        // A cast's callee is in neither hidden list, so it needs no case of
        // its own. A literal's can be an outlined copy, which is.
        if arrayLiteralPlaceholder(callee: callee) != nil { return .rendered }
        if isRuntimeNoise(insn) { return .hidden(runtimeNoiseRule(callee)) }
        if isGenericPlumbingCallee(insn) { return .hidden(.genericPlumbing) }
        return .rendered
    }

    /// Which kind of runtime bookkeeping a hidden callee is.
    static func runtimeNoiseRule(_ callee: String) -> CallHidingRule {
        if callee.hasPrefix("__chkstk") { return .stackProbe }
        if callee.hasPrefix("swift_task_alloc") || callee.hasPrefix("swift_task_dealloc") { return .taskAllocation }
        if callee.hasPrefix("swift_beginAccess") || callee.hasPrefix("swift_endAccess") { return .exclusivity }
        if callee.hasPrefix("swift_isUniquelyReferenced") { return .uniquenessCheck }
        if callee.lowercased().contains("autorelease") { return .autorelease }
        return .referenceCount
    }

    /// A named call this view shows no statement for: runtime bookkeeping or
    /// generic plumbing. A call whose result another statement prints is
    /// shown there.
    static func isHiddenCall(_ insn: Instruction) -> Bool {
        (insn.controlFlow == .call || insn.controlFlow == .branch)
            && !insn.resultConsumed && calleeName(of: insn) != nil
    }

    /// The body of a function that is one return instruction.
    static let onlyReturnNote = "// nothing but a return"

    /// The body of a function with instructions and no recovered statement.
    /// It says what was seen and never that the body is pure: an
    /// instruction with no statement may still write memory, and a hidden
    /// runtime call is an effect. A body with no instruction at all has
    /// `noDecodedInstructionNote`.
    static func noStatementNote(instructions: Int, hiddenCalls: Int) -> String {
        let seen = "\(instructions) instruction\(instructions == 1 ? "" : "s")"
        guard hiddenCalls > 0 else { return "// no statement recovered from \(seen)" }
        return "// no statement recovered from \(seen): \(hiddenCalls) runtime call\(hiddenCalls == 1 ? "" : "s") hidden"
    }

    /// The name a `var name = value` declaration binds.
    static func declaredName(_ declaration: String) -> String {
        String(declaration.dropFirst("var ".count).prefix { $0 != " " })
    }

    /// Whether `text` holds `word` as a whole identifier.
    static func readsWord(_ word: String, in text: String) -> Bool {
        func isIdentifier(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" }
        var rest = text[...]
        while let range = rest.range(of: word) {
            let before = range.lowerBound == text.startIndex ? nil : text[text.index(before: range.lowerBound)]
            let after = range.upperBound == text.endIndex ? nil : text[range.upperBound]
            if !(before.map(isIdentifier) ?? false), !(after.map(isIdentifier) ?? false) { return true }
            rest = text[range.upperBound...]
        }
        return false
    }

    /// A span whose last instruction can go on to the next address ends at a
    /// boundary, not at an exit: an assembly label the linker listed as a
    /// function start (`loop_top` inside `_outer`, `_outer+4` in
    /// LC_FUNCTION_STARTS) cut one function in two, and the first half
    /// rendered as a complete leaf that returns nothing, though it runs on
    /// into the loop and returns from there. Said, not hidden. A call last
    /// is left alone: it may not return (`bl abort` before the next
    /// function).
    /// Alignment `nop`s are padding, not the span's last instruction: a
    /// `bl runtime.throw; nop` ends at the call, and a span of padding alone
    /// continues into nothing.
    var fallThroughNote: String? {
        guard let end = instructions.last,
              let last = instructions.last(where: { !$0.text.hasPrefix("nop") }), !last.isTrap,
              last.controlFlow == .sequential || last.controlFlow == .conditionalBranch
        else { return nil }
        return "// continues into 0x\(String(end.address + 4, radix: 16)): this span ends at a boundary, not a return"
    }

    /// A source-level statement recovered from an instruction. Calls retain
    /// their richer message-send rendering; direct stores to a known Swift
    /// field or Objective-C ivar reuse the field annotation from disassembly.
    static func pseudoStatement(of insn: Instruction, hideRuntime: Bool) -> String? {
        // A path that throws after this instruction (a throw merged into the
        // shared epilogue): its own statement, then the throw.
        if insn.thenThrows {
            let thrown = insn.facts.thrownValue ?? "?"
            let note = Self.thenThrowPrefix + thrown
            let rest = insn.annotation.map {
                $0.replacingOccurrences(of: "  " + note, with: "").replacingOccurrences(of: note, with: "")
            }
            var facts = insn.facts
            facts.thenThrows = false
            let base = Instruction(
                address: insn.address, text: insn.text, annotation: rest?.isEmpty == false ? rest : nil,
                controlFlow: insn.controlFlow, branchTarget: insn.branchTarget,
                callArguments: insn.callArguments, callSelf: insn.callSelf,
                resultConsumed: insn.resultConsumed, sourceType: insn.sourceType, detail: insn.detail,
                calleeDisplayName: insn.calleeDisplayName, callee: .kept(insn.callee), facts: facts)
            return pseudoStatement(of: base, hideRuntime: hideRuntime).map { "\($0)\nthrow \(thrown)" } ?? "throw \(thrown)"
        }
        if insn.isTrap { return "trap()" }
        // An unproved tail result still executes its call. Keep that typed
        // effect before the exit; other exit statements precede ordinary notes.
        if let exit = insn.exit {
            if let call = insn.callBeforeReturn { return "\(call)\n\(exit.statement)" }
            return exit.statement
        }
        // The statement (a field write, a yield, an executor hop, `self =
        // …`) is noted ahead of the binding, so it wins.
        if let statement = insn.statement { return statement.text }
        // `let r0 = call(...)`: a call whose result is read more than once,
        // bound once so the call is not spelled out (executed) at every use.
        if let binding = insn.binding { return binding.statement }
        return callStatement(of: insn, hideRuntime: hideRuntime)
    }

    /// The pseudo statement for a call or resolved tail-call instruction
    /// (`callee(args)`, or `[receiver doThing:]` for a message send), or nil if
    /// `insn` is not a call boundary or is hidden runtime bookkeeping.
    static func callStatement(of insn: Instruction, hideRuntime: Bool) -> String? {
        guard insn.controlFlow == .call || insn.controlFlow == .branch else { return nil }
        guard let callee = calleeName(of: insn) else {
            // An unknown target does not make the call pure: it is an effect,
            // and its arguments may be the only rendering of earlier calls'
            // results. The observed register values are not a claimed
            // signature, so they are listed as recovered values, not arguments.
            if insn.controlFlow == .branch, let target = insn.indirectJumpTarget {
                // A suspension is a call; any other indirect `br` may be a
                // tail call or an unrecovered jump table, so it is a jump.
                if let binding = insn.awaitBinding {
                    let call = "indirect_call(\(target))"
                    return binding.isEmpty ? "await \(call)" : "let \(binding) = await \(call)"
                }
                let comment = target == "?" ? "/* unresolved indirect branch @ 0x\(String(insn.address, radix: 16)) */ " : ""
                // Where the jump goes is not known, so neither is what
                // reads the registers its block set: they are named.
                let set = target == "?" && !insn.facts.setBeforeJump.isEmpty
                    ? "// set before the jump: \(insn.facts.setBeforeJump.joined(separator: ", "))\n" : ""
                return "\(set)\(comment)indirect_jump(\(target))"
            }
            guard insn.controlFlow == .call else { return nil }
            // The list is what was tracked, never the whole call: a register
            // left untouched since the entry is trimmed as possibly stale, yet
            // may be an argument (`gp(a, b)` with a and b still in x0 and x1
            // read `recovered_args: []`). It always ends in `…`.
            let arguments = (insn.callArguments ?? []) + ["…"]
            // A direct `bl` to an address no function name covers (a body
            // merged with its callee where no boundary was recorded) is no
            // indirect call: its target is known, only unnamed.
            if let target = insn.branchTarget {
                return "sub_\(String(target, radix: 16))(recovered_args: [\(arguments.joined(separator: ", "))])"
            }
            // The function called is known, a value another call returned;
            // its parameters are not laid out, so the values stay recovered.
            if let target = insn.functionValueTarget {
                return "\(target)(recovered_args: [\(arguments.joined(separator: ", "))])"
            }
            // The member a C++ class declares in the vtable word called:
            // which override runs is the object's to say.
            if let member = insn.virtualCallTarget {
                return "indirect_call(\(member), recovered_args: [\(arguments.joined(separator: ", "))])"
            }
            // A block's invoke: the block called is known and is x0, the
            // object its invoke function takes first. It is the target, so
            // it is not listed again; `callArguments` keeps it.
            if let target = insn.blockInvokeTarget {
                return "\(target)(recovered_args: [\(arguments.dropFirst().joined(separator: ", "))])"
            }
            // The continuation of a coroutine accessor: the frame buffer
            // and the abort flag are the whole call, so nothing else is
            // listed.
            if let ramp = insn.coroutineCompletion {
                // A `yielding` accessor's name keeps its ` : Type`.
                let name = ramp.range(of: " : ").map { String(ramp[..<$0.lowerBound]) } ?? ramp
                return "resume \(name)()"
            }
            if let ramp = insn.coroutineResume {
                return "resume \(strippedCallee(ramp, closureOwner: nil))(abort: \(insn.coroutineResumeAborts))"
            }
            return "/* unresolved call @ 0x\(String(insn.address, radix: 16)) */ indirect_call(?, recovered_args: [\(arguments.joined(separator: ", "))])"
        }
        guard !insn.resultConsumed else { return nil }
        let rawArguments = insn.callArguments ?? []
        // A dynamic cast reads its target type from the metadata argument that the
        // plumbing strip below would remove, so recognize it on the raw arguments
        // first.
        if hideRuntime, let cast = swiftCastIdiom(callee: callee, arguments: rawArguments) { return cast }
        if hideRuntime, let literal = arrayLiteralPlaceholder(callee: callee) { return literal }
        if hideRuntime, isRuntimeNoise(insn) || isGenericPlumbingCallee(insn) { return nil }
        let arguments = hideRuntime ? strippingGenericPlumbing(rawArguments, callee: callee) : rawArguments
        if let send = MessageSend(callee: callee, arguments: arguments, takesCommand: !insn.isDirectObjCMethod,
                                  provesSuper: insn.facts.provesObjCSuperSend) {
            // The send of an imported-async await (`completionSends`).
            return insn.awaitBinding == nil ? send.rendered : "await \(send.rendered)"
        }
        if let idiom = objcRuntimeIdiom(callee: callee, arguments: arguments) { return idiom }
        // A Swift method's receiver arrives in x20, not x0, so show it as an
        // explicit `self:` rather than letting it vanish from the call.
        if insn.isSelfDispatch {
            let call = "\(selfDispatchCall(insn.calleeDisplayName ?? callee, typeOfSelf: insn.facts.selfDispatchTakesTypeOfSelf))(\(arguments.joined(separator: ", ")))"
            guard let binding = insn.awaitBinding else { return call }
            return binding.isEmpty ? "await \(call)" : "let \(binding) = await \(call)"
        }
        let parts = (insn.callSelf ?? (insn.facts.receiverUnplaced ? "?" : nil)).map { ["self: \($0)"] + arguments } ?? arguments
        let role = insn.facts.calleeRole ?? ""
        let call = "\(role)\(strippedCallee(insn.calleeDisplayName ?? callee, closureOwner: insn.facts.closureOwner))(\(parts.joined(separator: ", ")))"
        // A suspension point: the tail call is an `await`, and its result is
        // bound to the name the resume funclet reads it under, when proven.
        guard let binding = insn.awaitBinding else { return call }
        return binding.isEmpty ? "await \(call)" : "let \(binding) = await \(call)"
    }

    /// The note on a `br` through a register to no known function, followed
    /// by the rendered register value or `?` (`Instruction.indirectJumpTarget`).
    static let indirectJumpNote = "jump="
    /// The note on a `blr` through a function value a call returned,
    /// followed by that call (`Instruction.functionValueTarget`).
    static let functionValueNote = "through="
    /// The note on a `blr` through a word of a C++ vtable, followed by
    /// the declared member (`Instruction.virtualCallTarget`).
    static let virtualCallNote = "virtual="
    /// The note on a `blr` through the invoke word of a copied block,
    /// followed by that block (`Instruction.blockInvokeTarget`).
    static let blockInvokeNote = "invoke="
    /// The note on a `blr` that completes a legacy coroutine accessor's
    /// activation, followed by its ramp (`Instruction.coroutineResume`).
    static let coroutineResumeNote = "resume="
    /// The same on the caller's unwind path, where the abort flag is
    /// true (`Instruction.coroutineResumeAborts`).
    static let coroutineAbortNote = "resume-abort="
    /// The note on a `blr` that completes a `yielding` accessor's
    /// activation, followed by its ramp (`Instruction.coroutineCompletion`).
    static let coroutineCompletionNote = "complete="
    /// `error-edge=0x…`: the successor a test reaches only by throwing.
    static let errorEdgeNote = "error-edge="

    /// The note on the last instruction of a path that throws into a shared
    /// epilogue.
    /// The note of a path that throws after its instruction: the prefix,
    /// then the error or `?`.
    static let thenThrowPrefix = "then throw "

    /// ARC runtime helpers that are exact lowerings of a source message send,
    /// rendered back as that send.
    ///
    /// Each is a *faithful* rewrite — helper and bracket form denote the same
    /// call — so composing them reproduces the source rather than approximating
    /// it: `objc_alloc(objc_opt_class(self))` becomes `[[self class] alloc]`,
    /// which is exactly what was written.
    ///
    /// That composition is the reason the inner call is rendered rather than
    /// re-attributed. The lowering is the reverse of what it looks like,
    /// measured against clang:
    ///
    ///     [self alloc]           (self is a Class)     -> objc_alloc(self)
    ///     [[self class] alloc]   (self is an instance)  -> objc_alloc(objc_opt_class(self))
    ///
    /// so collapsing the composed form to `[self alloc]` drops the `class` call —
    /// and on an instance receiver prints something that is not valid ObjC at
    /// all, since `alloc` is a class method.
    ///
    /// Operands are rendered, never dropped: `objc_alloc()` would claim the call
    /// takes no argument, which is false. The send is proven by the callee; only
    /// its receiver is unknown, so that is what `?` says.
    static func objcRuntimeIdiom(callee: String, arguments: [String]) -> String? {
        func operand(_ index: Int) -> String {
            index < arguments.count ? arguments[index] : "?"
        }
        switch callee {
        case "objc_opt_class":     return "[\(operand(0)) class]"
        case "objc_opt_self":      return operand(0)
        case "objc_alloc":         return "[\(operand(0)) alloc]"
        case "objc_allocWithZone": return "[\(operand(0)) allocWithZone:nil]"
        case "objc_alloc_init":    return "[[\(operand(0)) alloc] init]"
        // The runtime sends +new when the class overrides it, so the call
        // is `new`, not `alloc` then `init`.
        case "objc_opt_new":       return "[\(operand(0)) new]"
        case "objc_opt_isKindOfClass":
            return "[\(operand(0)) isKindOfClass:\(operand(1))]"
        case "objc_opt_respondsToSelector":
            return "[\(operand(0)) respondsToSelector:\(operand(1))]"
        default:
            return nil
        }
    }

    /// A Swift dynamic cast (`x as? T` / `x as! T`) recovered from the runtime
    /// call the compiler lowers it to. Read from the *raw* arguments, before
    /// `strippingGenericPlumbing` removes the target-type metadata — for a cast
    /// that metadata IS the source-level type, not scaffolding.
    ///
    /// The conditional/unconditional split is exact: the class/metatype helpers
    /// spell `Unconditional` in their name (`as!`), and the general
    /// `swift_dynamicCast` carries it in `DynamicCastFlags.Unconditional` (bit 0)
    /// of its flags operand. Returns nil — leaving the raw call — when the target
    /// type is an unrecoverable mangled-name instantiation or the flags are
    /// unknown, so the cast is never rendered with a guessed type or direction.
    ///
    /// The metatype helpers take two metadata pointers and return the first:
    /// the value cast is a type, and the target metadata names the instance
    /// type (`swift_dynamicCastMetatype(sourceType, targetType)`,
    /// include/swift/Runtime/Casting.h). `x as? C.Type` is a question about
    /// subclassing, not about an object, and printed without `.Type` it read
    /// `(x as? C)`.
    static func swiftCastIdiom(callee: String, arguments: [String]) -> String? {
        func cast(object: String, targetArgument: String, forced: Bool, metatype: Bool = false) -> String? {
            guard let type = swiftTypeName(fromMetadata: targetArgument) else { return nil }
            return "(\(object) \(forced ? "as!" : "as?") \(type)\(metatype ? ".Type" : ""))"
        }
        switch callee {
        case "swift_dynamicCastClass", "swift_dynamicCastObjCClass", "swift_dynamicCastUnknownClass":
            guard arguments.count >= 2 else { return nil }
            return cast(object: arguments[0], targetArgument: arguments[1], forced: false)
        case "swift_dynamicCastClassUnconditional", "swift_dynamicCastObjCClassUnconditional",
             "swift_dynamicCastUnknownClassUnconditional":
            guard arguments.count >= 2 else { return nil }
            return cast(object: arguments[0], targetArgument: arguments[1], forced: true)
        case "swift_dynamicCastMetatype":
            guard arguments.count >= 2 else { return nil }
            return cast(object: arguments[0], targetArgument: arguments[1], forced: false, metatype: true)
        case "swift_dynamicCastMetatypeUnconditional":
            guard arguments.count >= 2 else { return nil }
            return cast(object: arguments[0], targetArgument: arguments[1], forced: true, metatype: true)
        case "swift_dynamicCast":
            // (dest, src, srcType, targetType, flags): the value is `src`, the
            // type is `targetType`, and `dest` is the out-parameter it's written
            // through — not a source expression, so it isn't shown.
            // Its result is a Bool, whether the cast succeeded
            // (RuntimeFunctions.def: `Int1Ty`); the cast value goes to `dest`.
            // As `(src as? T)` a `-> Bool` function read as returning the
            // Optional: `isInt<T>(_ a: T) -> Bool { a is Int }` rendered
            // `return (? as? Swift.Int)`.
            guard arguments.count >= 5, let forced = castFlagsUnconditional(arguments[4]),
                  let rendered = cast(object: arguments[1], targetArgument: arguments[3], forced: forced)
            else { return nil }
            return forced ? rendered : "(\(rendered) != nil)"
        default:
            return nil
        }
    }

    /// The Swift type named by a metadata argument, or nil when the argument
    /// does not name one complete type.
    ///
    /// `type metadata for X` is X whole. The name was cut at its first `(`
    /// to drop an accessor's call arguments, which also cut a type that
    /// contains one: `x as? Shelf<(Int, Int)>` rendered `as? Cast.Shelf<`,
    /// and a tuple target named nothing.
    ///
    /// `type metadata accessor for N(…)` is a call. With no argument, or
    /// a constant metadata request alone, N is not generic and the result
    /// is N.
    /// With more, N is generic and the arguments are its parameters, which
    /// the spelling N does not carry: `x as? Shelf<T>` rendered
    /// `as? Cast.Shelf`, a type the program does not have. That declines,
    /// and the cast stays the runtime call it is.
    static func swiftTypeName(fromMetadata argument: String) -> String? {
        for prefix in ["type metadata for ", "type metadata pattern for "] where argument.hasPrefix(prefix) {
            let name = argument.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? nil : name
        }
        let accessor = "type metadata accessor for "
        guard argument.hasPrefix(accessor) else { return nil }
        let call = argument.dropFirst(accessor.count)
        // The call's own argument group is the last, balanced one: a name
        // can open with a group of its own (`(extension in M):N.T`).
        guard call.hasSuffix(")") else { return nil }
        var depth = 0
        var open: Substring.Index?
        for index in call.indices.reversed() {
            if call[index] == ")" { depth += 1 }
            if call[index] == "(" {
                depth -= 1
                if depth == 0 { open = index; break }
            }
        }
        guard let open else { return nil }
        let name = call[..<open].trimmingCharacters(in: .whitespaces)
        let arguments = splitTopLevelArguments(call[call.index(after: open)..<call.index(before: call.endIndex)])
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        // The one argument a non-generic accessor takes is its request: a
        // constant, or the result of an earlier call. After a failed
        // `as?` the compiler reuses that cast's nil, still in x0, as the
        // zero request of the next class's accessor, and `accessor for
        // M.Two(r1)` named no type: the second cast printed
        // `swift_dynamicCastClass(r0)`, its class gone. `…` is an unproven
        // list, and `?` an unknown argument: neither shows the accessor
        // takes no type.
        let isRequest = arguments.first.map { text in
            if text.wholeMatch(of: #/r[0-9]+/#) != nil { return true }
            let digits = text.hasPrefix("0x") ? text.dropFirst(2) : Substring(text)
            return !digits.isEmpty && digits.allSatisfy(\.isHexDigit)
        } ?? true
        guard !name.isEmpty, arguments.count <= 1, isRequest else { return nil }
        // A system type the SDK table gives key arguments is generic
        // however few arguments its rendered call kept.
        if let keys = SDKMetadataAccessors.keyArguments[name], keys > 0 { return nil }
        return name
    }

    /// Whether a `swift_dynamicCast` flags operand has `DynamicCastFlags`'
    /// `Unconditional` bit (0x1) set — i.e. the cast is `as!`. Nil when the
    /// operand isn't a recovered immediate, so the caller can decline to guess.
    static func castFlagsUnconditional(_ argument: String) -> Bool? {
        let value = argument.hasPrefix("0x")
            ? UInt64(argument.dropFirst(2), radix: 16)
            : UInt64(argument)
        return value.map { $0 & 0x1 != 0 }
    }

    /// An Objective-C message send recovered from a call, in either dispatch
    /// shape the compiler emits.
    struct MessageSend {
        var receiver: String
        var selector: String
        var arguments: [String]

        /// Recognise a message send.
        ///
        /// Two shapes exist. Since Xcode 14 the compiler emits a per-selector
        /// stub and the selector lands in the callee's name
        /// (`objc_msgSend$setBool:forKey:`). Older code (and
        /// `-fno-objc-msgsend-selector-stubs`) materialises the selector into x1
        /// at the call site instead, where value tracking recovers it as a
        /// `@selector(…)` literal.
        ///
        /// Either way `x0` is the receiver and `x1` is `_cmd`, so the selector's
        /// own arguments start at `x2`.
        /// A direct method (`takesCommand: false`) has no `_cmd`: its
        /// arguments start at x1.
        /// A super send is `[super sel]` only when `provesSuper`: its
        /// objc_super pair is self and the owner's superref. Otherwise it is
        /// no message send here, and renders as the runtime call.
        init?(callee: String, arguments: [String], takesCommand: Bool = true, provesSuper: Bool) {
            let selector: String
            var isSuper = false
            if callee.hasPrefix("objc_msgSend") {
                isSuper = callee.hasPrefix("objc_msgSendSuper")
                guard !isSuper || provesSuper else { return nil }
                if let marker = callee.firstIndex(of: "$") {
                    selector = String(callee[callee.index(after: marker)...])
                } else if arguments.count >= 2, let literal = Self.selectorLiteral(arguments[1]) {
                    selector = literal
                } else {
                    return nil
                }
            } else if let direct = Self.directMethodSelector(callee) {
                selector = direct
            } else {
                return nil
            }
            guard !selector.isEmpty else { return nil }
            self.receiver = isSuper ? "super" : (arguments.first ?? "?")
            self.selector = selector
            self.arguments = Array(arguments.dropFirst(takesCommand ? 2 : 1))
        }

        private static func selectorLiteral(_ text: String) -> String? {
            guard text.hasPrefix("@selector("), text.hasSuffix(")") else { return nil }
            return String(text.dropFirst("@selector(".count).dropLast())
        }

        /// The selector of a statically-dispatched call whose callee is spelled
        /// `-[Class selector]` / `+[Class selector]` (a direct IMP call the
        /// compiler emitted instead of a msgSend). It takes the same
        /// `(self, _cmd, args…)` ABI as a message send, so x0 is the receiver and
        /// the selector's arguments still begin at x2 — rendering identically as
        /// `[receiver selector]` rather than the raw `-[Class sel](self, …)`.
        static func directMethodSelector(_ callee: String) -> String? {
            guard callee.hasPrefix("-[") || callee.hasPrefix("+["), callee.hasSuffix("]") else { return nil }
            let inner = callee.dropFirst(2).dropLast()
            guard let space = inner.firstIndex(of: " ") else { return nil }
            let selector = inner[inner.index(after: space)...]
            guard !selector.isEmpty, !selector.contains(" ") else { return nil }
            return String(selector)
        }

        /// Foundation selector families whose final source arguments continue
        /// after the colon-delimited fixed parameters.
        /// How many variadic arguments a printf-style format consumes, from its
        /// rendered literal (`@"%ld %@"`), or nil when that is not provable: a
        /// truncated literal, a `*` width or precision (an extra argument), a
        /// positional `%1$d`, or any specifier this parser does not know. On
        /// Apple arm64 each variadic argument is one 8-byte stack slot.
        static func formatArgumentCount(_ literal: String) -> Int? {
            formatArgumentKinds(literal)?.count
        }

        /// What one printf-style conversion passes. On Apple arm64 `long
        /// double` is `double`, so a floating conversion bare or with `l` or
        /// `L` is a double's eight bytes; with any other length modifier it
        /// is `unsized` and renders as its bits.
        enum FormatArgumentKind: Equatable, Sendable {
            case integer, floating, pointer, unsized
        }

        /// Each variadic argument a printf-style format consumes, in order,
        /// or nil when that is not provable (see `formatArgumentCount`).
        static func formatArgumentKinds(_ literal: String) -> [FormatArgumentKind]? {
            var text = Substring(literal)
            if text.hasPrefix("@") { text = text.dropFirst() }
            guard text.hasPrefix("\""), text.hasSuffix("\""), !text.hasSuffix("…\""), text.count >= 2
            else { return nil }
            let characters = Array(text.dropFirst().dropLast())
            var kinds: [FormatArgumentKind] = [], index = 0
            while index < characters.count {
                guard characters[index] == "%" else { index += 1; continue }
                index += 1
                guard index < characters.count else { return nil }
                if characters[index] == "%" { index += 1; continue }
                while index < characters.count, "-+ #0'".contains(characters[index]) { index += 1 }
                while index < characters.count, characters[index].isNumber { index += 1 }
                if index < characters.count, characters[index] == "." {
                    index += 1
                    while index < characters.count, characters[index].isNumber { index += 1 }
                }
                // `*` takes an argument; `$` reorders them. Neither is counted soundly.
                guard index < characters.count, characters[index] != "*", characters[index] != "$"
                else { return nil }
                let lengthStart = index
                while index < characters.count, "hlqLjzt".contains(characters[index]) { index += 1 }
                let length = String(characters[lengthStart ..< index])
                guard index < characters.count, "diouxXfFeEgGaAcsSpn@C".contains(characters[index])
                else { return nil }
                let conversion = characters[index]
                if "fFeEgGaA".contains(conversion) {
                    kinds.append(["", "l", "L"].contains(length) ? .floating : .unsized)
                } else if "diouxXcC".contains(conversion) {
                    kinds.append(.integer)
                } else {
                    kinds.append(.pointer)
                }
                index += 1
            }
            return kinds
        }

        /// For each variadic argument a printf-style format consumes, the
        /// integer type its conversion reads it at, "" for any other
        /// argument; nil where `formatArgumentKinds` is. A caller passes a
        /// narrow value in a whole slot (`printf("%d", -1)` stores
        /// 0xffffffff), and the conversion says how much of it counts:
        /// `%d` an Int32, `%hd` an Int16, `%hhd` an Int8, `%ld` an Int, and
        /// the unsigned conversions (`o u x X`) the UInt of that width.
        static func formatIntegerTypes(_ literal: String) -> [String]? {
            guard formatArgumentKinds(literal) != nil else { return nil }
            var text = Substring(literal)
            if text.hasPrefix("@") { text = text.dropFirst() }
            let characters = Array(text.dropFirst().dropLast())
            var types: [String] = [], index = 0
            while index < characters.count {
                guard characters[index] == "%" else { index += 1; continue }
                index += 1
                if characters[index] == "%" { index += 1; continue }
                while index < characters.count, "-+ #0'".contains(characters[index]) { index += 1 }
                while index < characters.count, characters[index].isNumber { index += 1 }
                if index < characters.count, characters[index] == "." {
                    index += 1
                    while index < characters.count, characters[index].isNumber { index += 1 }
                }
                let lengthStart = index
                while index < characters.count, "hlqLjzt".contains(characters[index]) { index += 1 }
                let length = String(characters[lengthStart ..< index])
                let conversion = characters[index]
                index += 1
                let signed = "di".contains(conversion)
                guard signed || "ouxX".contains(conversion) else { types.append(""); continue }
                let bits: Int? = switch length {
                case "": 32
                case "h": 16
                case "hh": 8
                case "l", "ll", "q", "j", "z", "t": 64
                default: nil
                }
                guard let bits else { types.append(""); continue }
                types.append(bits == 64 ? (signed ? "Swift.Int" : "Swift.UInt") : "Swift.\(signed ? "" : "U")Int\(bits)")
            }
            return types
        }

        static func isVariadicSelector(_ selector: String) -> Bool {
            guard !selector.contains("arguments:") else { return false }
            // The SDK's declarations name the rest: `stringByAppendingFormat:`
            // and `raise:format:` dropped their format arguments with no `…`.
            return selector.hasSuffix("WithFormat:")
                || selector.hasSuffix("appendFormat:")
                || selector.hasSuffix("WithObjects:")
                || selector.hasSuffix("WithObjectsAndKeys:")
                || SDKVariadicSelectors.all.contains(selector)
        }

        /// `[receiver setBool:1 forKey:@"k"]`, or `[receiver reload]` for a
        /// selector that takes none.
        var rendered: String {
            guard selector.contains(":") else { return "[\(receiver) \(selector)]" }
            // `setBool:forKey:` splits to ["setBool", "forKey", ""] — the trailing
            // empty piece is the final colon, so drop it, then pair each keyword
            // with its argument.
            let keywords = selector.split(separator: ":", omittingEmptySubsequences: false).dropLast()
            let pieces = keywords.enumerated().map { index, keyword in
                "\(keyword):\(index < arguments.count ? arguments[index] : "?")"
            }
            var body = pieces.joined(separator: " ")
            if Self.isVariadicSelector(selector), arguments.count > keywords.count {
                body += ", " + arguments.dropFirst(keywords.count).joined(separator: ", ")
            }
            return "[\(receiver) \(body)]"
        }
    }

    /// The callee of a call or branch: the name fixed when its target was
    /// named (`Instruction.callee`). Anything else is parsed from its text and
    /// annotation as the instruction stands.
    static func calleeName(of insn: Instruction) -> String? {
        if insn.controlFlow == .call || insn.controlFlow == .branch { return insn.callee }
        return parsedCalleeName(text: insn.text, annotation: insn.annotation)
    }

    /// Best-effort callee name from the demangled annotation or objdump's
    /// stub/operand text.
    static func parsedCalleeName(text: String, annotation: String?) -> String? {
        // objdump tells us the real callee behind a stub.
        if text.contains("symbol stub for: ") {
            if let demangled = demangledName(from: annotation) { return demangled }
            if let range = text.range(of: "symbol stub for: ") {
                let raw = text[range.upperBound...].prefix { !$0.isWhitespace && $0 != ";" }
                return stripUnderscores(String(raw))
            }
        }
        // Direct call: prefer the demangled annotation, else a resolved
        // `→ name` target (the in-process path), else the symbol operand.
        if let demangled = demangledName(from: annotation) { return demangled }
        if let annotation, let arrow = annotation.range(of: "→ ") {
            let name = stripNotes(String(annotation[arrow.upperBound...]))
            if !name.isEmpty { return name }
        }
        let fields = text.split(whereSeparator: { $0 == " " || $0 == "\t" })
        if fields.count >= 2 {
            let operand = String(fields[1])
            if operand.hasPrefix("_") { return stripUnderscores(operand) }
        }
        return nil
    }

    /// The demangled-name portion of an annotation (before the `  args(…)` we
    /// appended). Nil when the annotation is only arguments or a `→` reference.
    private static func demangledName(from annotation: String?) -> String? {
        guard let annotation else { return nil }
        let base = stripNotes(annotation)
        if base.isEmpty || base.hasPrefix("args(") || base.hasPrefix("self=") || base.hasPrefix("→")
            || base.hasPrefix("await=") || base.hasPrefix(indirectJumpNote) || base.hasPrefix(functionValueNote) || base.hasPrefix(virtualCallNote) || base.hasPrefix(blockInvokeNote) || base.hasPrefix(coroutineResumeNote) || base.hasPrefix(coroutineAbortNote) || base.hasPrefix(coroutineCompletionNote) || base.hasPrefix(errorEdgeNote) || base.hasPrefix("swift-exit=")
            || base.hasPrefix(thenThrowPrefix) || base == directObjCMethodNote
            // A loop's counters declared on the `b` that enters it.
            || base.hasPrefix("loop-entry: ") {
            return nil
        }
        return base
    }

    /// Whether `callee` is a compiler-generated helper whose convention has no
    /// `self`: metadata and witness-table accessors take their arguments in
    /// x0 and up, and an outlined copy or destroy takes addresses. x20 at a
    /// call to one is the caller's. (A `merged` method is still a method, so
    /// only merged helpers count.)
    static func takesNoSelf(_ callee: String) -> Bool {
        let name = callee.hasPrefix("merged ") ? callee.dropFirst("merged ".count) : callee[...]
        return selflessHelperPrefixes.contains(where: name.hasPrefix)
    }

    private static let selflessHelperPrefixes = [
        "outlined ", "type metadata accessor for ", "lazy protocol witness table accessor for ",
        "base witness table accessor for ", "associated type witness table accessor for ",
        "associated type metadata accessor for ",
    ]

    /// Whether `callee` receives its type as a thin metatype: a static member
    /// or an initializer of a struct or enum the index proves one. A thin
    /// metatype occupies no register, so x20 at the call is the caller's, not
    /// `self`. (An instance method of a large or `mutating` value does take
    /// `self` in x20, so it is not one.) The owner is the member's own
    /// context: the name without the member (and an accessor keyword), so a
    /// class nested in a struct is the class (`BoxA.Holder.init` is
    /// `BoxA.Holder`'s, not `BoxA`'s).
    static func receivesThinMetatype(_ callee: String, classTypeIndex: ClassTypeIndex) -> Bool {
        let isStatic = callee.hasPrefix("static ")
        var name = isStatic ? callee.dropFirst("static ".count) : callee[...]
        // A type declared in an extension prints with its context,
        // `(extension in Foundation):Swift.String.Encoding`; so does the
        // evidence for it.
        var context = ""
        if name.hasPrefix("(extension in "), let colon = name.firstIndex(of: ":") {
            context = String(name[...colon])
            name = name[name.index(after: colon)...]
        }
        if let end = name.firstIndex(where: { $0 == "(" || $0 == "<" || $0 == " " }) { name = name[..<end] }
        guard isStatic || name.hasSuffix(".init") else { return false }
        guard var dot = name.lastIndex(of: ".") else { return false }
        if accessorKeywords.contains(String(name[name.index(after: dot)...])) {
            guard let property = name[..<dot].lastIndex(of: ".") else { return false }
            dot = property
        }
        let owner = String(name[..<dot])
        return classTypeIndex.isValueType(context + owner) || classTypeIndex.isValueType(owner)
    }

    /// Marks a call reached through `self`'s own vtable slot. The named
    /// implementation is self's class's; an override in a subclass runs
    /// instead when self is one, so the call is `self.member(…)`, not a static
    /// call to that implementation, and its call-graph edge is not proven.
    /// The note spells `Instruction.isSelfDispatch` for display.
    static let selfDispatchMarker = "  dispatch=self"
    /// The note on a call to a direct Objective-C method.
    static let directObjCMethodNote = "objc-direct"

    /// `self.member` for a self dispatch to `callee`. A class method or an
    /// allocating initializer takes the metatype, not the instance, so from
    /// an instance method its receiver is `type(of: self)` (`typeOfSelf`):
    /// `Self.kind()` read `self.kind()`. From a class method it is `self`.
    static func selfDispatchCall(_ callee: String, typeOfSelf: Bool) -> String {
        let stripped = strippedCallee(callee)
        let parts = stripped.split(separator: ".").map(String.init)
        let receiver = typeOfSelf ? "type(of: self)" : "self"
        // An accessor keeps its property: `self.value.getter`, never the
        // accessor keyword alone.
        if parts.count >= 2, accessorKeywords.contains(parts[parts.count - 1]) {
            return "\(receiver).\(parts[parts.count - 2]).\(parts[parts.count - 1])"
        }
        return "\(receiver).\(parts.last ?? stripped)"
    }

    /// Whether a vtable entry takes the class's metatype in x20, not an
    /// instance: a class method or property (`static M.C.kind() -> Int`)
    /// or a required initializer's allocating entry.
    static func selfDispatchReceivesMetatype(_ callee: String) -> Bool {
        callee.hasPrefix("static ") || callee.contains(".__allocating_init(")
    }

    private static let accessorKeywords: Set<String> = [
        "getter", "setter", "modify", "read", "unsafeAddressor", "unsafeMutableAddressor", "willset", "didset",
    ]

    /// Drop the notes value-tracking appends to an annotation (`self=…`,
    /// `args(…)`, `await=…`, `let r0 = …`, `return …`), leaving just the
    /// resolved name. Every note follows two spaces, which no name contains;
    /// cutting at four known markers let the semantic ones through, and the
    /// call graph named `swift_dynamicCastClass` as
    /// `swift_dynamicCastClass  let r0 = (? as? Reconstruction.Dog)`.
    private static func stripNotes(_ text: String) -> String {
        guard let cut = text.range(of: "  ")?.lowerBound else {
            // Nothing to strip: the text itself, which keeps sharing its
            // storage (a callee fact then costs no copy of the name).
            if let first = text.unicodeScalars.first, let last = text.unicodeScalars.last,
               !CharacterSet.whitespaces.contains(first), !CharacterSet.whitespaces.contains(last) {
                return text
            }
            return text.trimmingCharacters(in: .whitespaces)
        }
        return String(text[..<cut]).trimmingCharacters(in: .whitespaces)
    }

    /// The C name of a Mach-O symbol: one leading underscore is the linker's
    /// prefix; any more belong to the name (`___stack_chk_fail` is
    /// `__stack_chk_fail`, as the in-process paths spell it).
    private static func stripUnderscores(_ symbol: String) -> String {
        symbol.hasPrefix("_") ? String(symbol.dropFirst()) : symbol
    }

    /// A reabstraction thunk's name, under any `merged ` and `partial apply
    /// forwarder for ` prefixes.
    static func isReabstractionThunkName(_ name: String) -> Bool {
        var body = name[...]
        while true {
            if body.hasPrefix("merged ") { body = body.dropFirst("merged ".count) }
            else if body.hasPrefix("partial apply forwarder for ") {
                body = body.dropFirst("partial apply forwarder for ".count)
            } else { break }
        }
        return body.hasPrefix("reabstraction thunk ")
    }

    /// Drop a demangled name's trailing return clause and argument-label
    /// signature so the recovered `(args)` reads cleanly:
    /// `String.append(_:)` → `String.append`, `Tree.sum()` → `Tree.sum`.
    /// The owner a call to a closure names when the closure is not the
    /// caller's own: `merged closure #1 (TokenSyntax) -> Swift.Bool in
    /// G.visit(FunctionParameterSyntax) -> Kind`, branched to from
    /// `closure #1 … in G.visit(TupleTypeElementSyntax)`, read `merged
    /// closure #1 (?)`, the caller's own name. The owner is its name up to
    /// its signature's arrow, `G.visit(FunctionParameterSyntax)`, and a
    /// closure inside a closure keeps the chain. Nil for a name that is not
    /// a closure's, and for a closure of the caller or of the caller's own
    /// owner chain: a function's own closures, and a forwarder's or a
    /// sibling's, keep their short name.
    static func foreignClosureOwner(of callee: String, caller: String) -> String? {
        guard let owner = closureOwnerHead(of: callee) else { return nil }
        let callerChain = closureParts(of: caller).map { "\($0.closure) in \($0.owner)" } ?? head(of: caller)
        guard callerChain != owner, !callerChain.hasSuffix(" in \(owner)") else { return nil }
        return owner
    }

    /// A function's name up to its signature's arrow, without its effects,
    /// and an accessor's without its property's ` : Type`, which read as a
    /// call through the type (`….getter : Swift.String(?)`).
    /// A storage entity's arrow is its type's, not a signature's
    /// (`isStorageEntityName`), so its name ends before its ` : `. Cut at
    /// the arrow, the closure in the initializer of `let fnGlobal: (Int) ->
    /// Int` was named `closure #1 in variable initialization expression of
    /// M.fnGlobal : (Swift.Int)`, a type the variable does not have.
    private static func head(of name: String) -> String {
        var head = name
        if let arrow = topLevelRange(of: " -> ", in: head) {
            if let colon = topLevelRange(of: " : ", in: head), colon.lowerBound < arrow.lowerBound {
                head = String(head[..<colon.lowerBound])
            } else {
                head = String(head[..<arrow.lowerBound])
            }
        }
        if !head.contains(" in conformance "), let colon = topLevelRange(of: " : ", in: head),
           let keyword = head[..<colon.lowerBound].split(separator: ".").last,
           accessorKeywords.contains(String(keyword)) {
            head = String(head[..<colon.lowerBound])
        }
        while let effect = head.range(of: #" (async|throws|rethrows)(\([^()]*\))?$"#, options: .regularExpression) {
            head = String(head[..<effect.lowerBound])
        }
        return head
    }

    /// The closure part of a closure's name, `[prefix ]closure #N`, and its
    /// owner's head, or nil when the name is not a closure's.
    private static func closureParts(of name: String) -> (closure: Substring, owner: String)? {
        // Nearly no callee is a closure; the byte scan spares them the regex.
        guard mayNameClosure(name), let marker = name.range(of: #"closure #[0-9]+ "#, options: .regularExpression),
              let inRange = topLevelRange(of: " in ", in: String(name[marker.upperBound...]))
        else { return nil }
        let tail = String(name[marker.upperBound...])
        let owner = String(tail[inRange.upperBound...])
        guard !owner.isEmpty else { return nil }
        let closure = name[..<name.index(before: marker.upperBound)]
        if let inner = closureParts(of: owner) {
            return (closure, "\(inner.closure) in \(inner.owner)")
        }
        return (closure, head(of: owner))
    }

    private static func closureOwnerHead(of name: String) -> String? { closureParts(of: name)?.owner }

    /// Whether `name` contains `closure #`, in one pass over its bytes:
    /// `String.contains` on every callee of an image cost 0.8% of a
    /// libSwiftSyntax `xrefs` run.
    static func mayNameClosure(_ name: String) -> Bool {
        let needle = Array("closure #".utf8)
        var matched = 0
        for byte in name.utf8 {
            if byte == needle[matched] {
                matched += 1
                if matched == needle.count { return true }
            } else {
                matched = byte == needle[0] ? 1 : 0
            }
        }
        return false
    }

    /// `strippedCallee`, naming a foreign closure with its owner:
    /// `merged closure #1 in G.visit(FunctionParameterSyntax)`.
    static func strippedCallee(_ name: String, closureOwner: String?) -> String {
        guard closureOwner != nil, let parts = closureParts(of: name) else { return strippedCallee(name) }
        return "\(parts.closure) in \(parts.owner)"
    }

    static func strippedCallee(_ name: String) -> String {
        // A C++ symbol is called by its declaration's name.
        if let name = ItaniumName.callName(of: name) { return name }
        // A thunk's first arrow belongs to its source function type. Its
        // entire demangled name identifies the conversion and its suffix.
        if isReabstractionThunkName(name) { return name }
        // A suffix names a different function: the `.resume.0` half of a
        // `modify` coroutine is not its ramp. It ends the name, so it comes
        // off before any cut and goes back on after: a property of function
        // type (`f.modify : (Int) -> Int with unmangled suffix ".resume.0"`)
        // lost it at its own arrow, and the branch read as a call of `f.modify`.
        if let suffix = name.range(of: #" with unmangled suffix "[^"]*"$"#, options: .regularExpression) {
            return strippedCallee(String(name[..<suffix.lowerBound])) + name[suffix]
        }
        // A closure-propagated clause can leave an unclosed `[`, hiding
        // the signature's arrow. Strip the suffix and preserve its clauses.
        let core = Disassembler.withoutSpecializationClauses(name)
        if core.count < name.count, topLevelRange(of: " -> ", in: name) == nil {
            // A marker inside a literal or closure payload is not the end
            // of the clause. Keep the raw name if its suffix still has one.
            guard !core.contains("> of ") else { return name }
            return String(name.dropLast(core.count)) + strippedCallee(core)
        }
        var s = mergedCallName(name)
        // The signature's own arrow, not one inside a function-typed
        // parameter: `init(_:transform: (A.Element) async -> B?) -> Iterator`
        // cut at the first arrow rendered `init(_: A.AsyncIterator, transform: ()`.
        if let arrow = topLevelRange(of: " -> ", in: s) { s = String(s[..<arrow.lowerBound]) }
        // A property accessor's ` : Type` is the property's type, not part of
        // the call: `Foo.value.getter : Swift.Int()` read as a call through a
        // type, and a self dispatch to it was named `self.Int`. A protocol
        // witness keeps its `in conformance … : P` clause.
        if !s.contains(" in conformance "), let colon = topLevelRange(of: " : ", in: s),
           let keyword = s[..<colon.lowerBound].split(separator: ".").last,
           accessorKeywords.contains(String(keyword)) {
            s = String(s[..<colon.lowerBound])
        }
        // Effect specifiers follow the parameter list (`f(Swift.Int) async
        // throws`); they are not part of the callee's name, and left in place
        // they kept the parameter list from being recognised and stripped, so
        // such a call rendered `f(Swift.Int) async(arg0)`.
        while let effect = s.range(of: #" (async|throws|rethrows)(\([^()]*\))?$"#, options: .regularExpression) {
            s = String(s[..<effect.lowerBound])
        }
        guard s.hasSuffix(")") else { return s }
        var depth = 0
        // A raw identifier's brackets are part of its name: read backwards
        // it also runs from one backtick to the next.
        var inRawIdentifier = false
        for index in s.indices.reversed() {
            if s[index] == "`" { inRawIdentifier.toggle() }
            if inRawIdentifier { continue }
            if s[index] == ")" { depth += 1 }
            else if s[index] == "(" {
                depth -= 1
                if depth == 0 {
                    // A group after a `.` is a private name's discriminator,
                    // never a parameter list: `M.Cache.(Node in _5AAF…)`
                    // cut there read `M.Cache.(0, ?, ?, ?)`, the call of
                    // Cache's own accessor.
                    if index > s.startIndex, s[s.index(before: index)] == "." { return s }
                    let parameters = s[s.index(after: index)..<s.index(before: s.endIndex)]
                    return String(s[..<index]) + argumentLabelSuffix(parameters)
                }
            }
        }
        return s
    }

    /// A Swift function's name includes its argument labels, and two that
    /// differ only in them are different functions: `Double(bitPattern: i)`
    /// reinterprets the bits and `Double(i)` converts the value, so
    /// `Swift.Double.init(arg0)` named the wrong one. When any parameter has a
    /// label the callee keeps them, `Swift.Double.init(bitPattern:)(arg0)`;
    /// a function whose every parameter is unlabelled (`_`) keeps the bare
    /// name. A parameter is labelled when its demangled text opens with
    /// `label:` (`bitPattern: Swift.UInt64`, or `bitPattern:` alone).
    /// A label is any identifier, not an ASCII one only: a byte outside
    /// ASCII is part of one, and a raw identifier is everything between its
    /// backticks (swift/lib/Basic/Mangler.cpp, `appendRawIdentifierForRuntime`).
    /// Read as unlabelled, `U(größe: a)` and `U(b)` both rendered
    /// `U.init(…)`, the name of the second alone, and `init(größe:k:)`
    /// rendered `init(_:k:)`, which the image does not have.
    static func argumentLabelSuffix(_ parameters: Substring) -> String {
        // A plain scan, not a Regex: this runs for every call rendered, and
        // a Regex match per parameter cost 11% of `--structured` on
        // sample.debug.
        guard parameters.contains(":") else { return "" }
        let labels = DisassembledFunction.splitTopLevelArguments(parameters).map { parameter -> String in
            let utf8 = parameter.utf8
            let backtick = UInt8(ascii: "`")
            guard let first = utf8.first, first == UInt8(ascii: "_") || first >= 0x80 || first == backtick
                    || (first | 0x20) >= UInt8(ascii: "a") && (first | 0x20) <= UInt8(ascii: "z")
            else { return "_" }
            var end = utf8.startIndex
            if first == backtick {
                // A raw label ends at its closing backtick, which it
                // cannot contain.
                guard let close = utf8.dropFirst().firstIndex(of: backtick) else { return "_" }
                end = utf8.index(after: close)
            }
            while end < utf8.endIndex, first != backtick {
                let byte = utf8[end]
                let letter = (byte | 0x20) >= UInt8(ascii: "a") && (byte | 0x20) <= UInt8(ascii: "z")
                guard letter || byte == UInt8(ascii: "_") || (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9"))
                        || byte >= 0x80
                else { break }
                end = utf8.index(after: end)
            }
            guard end < utf8.endIndex, utf8[end] == UInt8(ascii: ":") else { return "_" }
            let next = utf8.index(after: end)
            guard next == utf8.endIndex || utf8[next] == UInt8(ascii: " ") else { return "_" }
            return String(parameter[..<end])
        }
        guard labels.contains(where: { $0 != "_" }) else { return "" }
        return "(" + labels.map { "\($0):" }.joined() + ")"
    }

    /// A call to a merged (`Tm`) function, without the type its symbol happens
    /// to name.
    ///
    /// LLVM's function merging keeps one body for functions that differ only
    /// in constants, which it now takes as arguments, and names it after
    /// whichever it kept: `storeEnumTagSinglePayload value witness for
    /// Reconstruction.OuterX.Wide` tail-called `merged
    /// storeEnumTagSinglePayload value witness for Reconstruction.IntQuad`, a
    /// type it has nothing to do with. The kind of function is shared by every
    /// caller; the type is not, so it reads `…`:
    ///
    ///     merged storeEnumTagSinglePayload value witness for …
    ///     merged protocol witness for Swift.Hashable.hashValue.getter : Swift.Int in conformance … : Swift.Hashable in M
    ///     merged ….hashValue.getter : Swift.Int
    ///
    /// The merged function's own header keeps its real symbol.
    static func mergedCallName(_ name: String) -> String {
        let prefix = "merged "
        guard name.hasPrefix(prefix) else { return name }
        var body = String(name.dropFirst(prefix.count))
        if let conformance = body.range(of: " in conformance "),
           let colon = body.range(of: " : ", range: conformance.upperBound..<body.endIndex) {
            body.replaceSubrange(conformance.upperBound..<colon.lowerBound, with: "…")
            return prefix + body
        }
        // `… value witness for T`, `outlined copy of T`: the type ends the name.
        if let subject = body.range(of: " for ", options: .backwards) ?? body.range(of: " of ", options: .backwards),
           !body[subject.upperBound...].contains("(") {
            body.replaceSubrange(subject.upperBound..., with: "…")
            return prefix + body
        }
        // `Context.member[.accessor][(parameters)][ : Type]`.
        let headEnd = [body.firstIndex(of: "("), body.range(of: " : ")?.lowerBound]
            .compactMap { $0 }.min() ?? body.endIndex
        let head = body[..<headEnd]
        guard var dot = head.lastIndex(of: ".") else { return name }
        let accessors: Set<Substring> = [
            "getter", "setter", "modify", "read", "willset", "didset", "unsafeAddressor", "unsafeMutableAddressor",
        ]
        if accessors.contains(head[head.index(after: dot)...]) {
            guard let memberDot = head[..<dot].lastIndex(of: ".") else { return name }
            dot = memberDot
        }
        let member = head[head.index(after: dot)...]
        guard !member.isEmpty, member.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." })
        else { return name }
        body.replaceSubrange(body.startIndex..<dot, with: "…")
        return prefix + body
    }

    /// Fixed-ABI runtime/libc entry points whose argument count is publicly
    /// stable, so a stale live register past the real parameter list is trimmed
    /// rather than printed as a fabricated argument (`abort([? x])` → `abort()`).
    ///
    /// Every entry must be the header's exact count, because an error in either
    /// direction is a wrong render. The "c-arity" layout pads to the count, so
    /// one too many prints a phantom `?` (`objc_loadWeakRetained(&slot, ?)`),
    /// and one too few drops a real argument (`exit()`). The count is also the
    /// tracer's `passedRegisters`: a frame address in a register past it is
    /// not treated as escaping into the call. An unknown callee returns nil
    /// and keeps every recovered value. Message sends are intentionally
    /// absent: their arity comes from the selector's colons, and
    /// `MessageSend` already pairs those.
    /// Whether a name in the table is a C library function's, which an
    /// in-image function may also be called (a vendored `qsort`, an
    /// `arc4random(long *, long)`): the table is then evidence only for calls
    /// that leave the image. Runtime entry points (`swift_`, `objc_`), the
    /// compiler's own per-module helpers (`__swift_project_boxed_…`) and
    /// demangled Swift entities (`lazy protocol witness table accessor for …`)
    /// name one function wherever it is.
    static func knownArityNameMayHaveTwin(_ callee: String) -> Bool {
        !(callee.hasPrefix("swift_") || callee.hasPrefix("__swift_") || callee.hasPrefix("objc_")
            || callee.hasPrefix("_os_log") || callee.contains(" ") || callee.contains("."))
    }

    /// Whether a callee's declared result fits in a word, so a test of w0
    /// (or a copy's low word) tests the whole result.
    static func resultFitsInWord(_ callee: String) -> Bool {
        switch callee {
        // swift/include/swift/Runtime/Enum.h:99 and :155, `unsigned`;
        // HeapObject.h:226-260 and :273, and Concurrency.h:1191, `bool`.
        case "swift_getEnumTagSinglePayloadGeneric", "swift_getEnumCaseMultiPayload",
             "swift_isUniquelyReferenced", "swift_isUniquelyReferenced_nonNull",
             "swift_isUniquelyReferenced_nonNull_bridgeObject", "swift_isUniquelyReferencedNonObjC",
             "swift_isUniquelyReferencedNonObjC_nonNull_bridgeObject", "swift_isUniquelyReferenced_native",
             "swift_isUniquelyReferenced_nonNull_native", "swift_isEscapingClosureAtFileLocation",
             "swift_task_isCurrentExecutor",
             // RuntimeFunctions.def: `swift_dynamicCast` returns Int1Ty.
             "swift_dynamicCast":
            return true
        default:
            // swift/include/swift/ABI/ValueWitness.def:167 and :263: both
            // tag witnesses return UINT_TYPE, `unsigned int`.
            if callee.hasPrefix("getEnumTag value witness for ")
                || callee.hasPrefix("getEnumTagSinglePayload value witness for ") {
                return true
            }
            guard let result = splitSignature(callee)?.result else { return false }
            return ["Swift.Bool", "Swift.Int8", "Swift.UInt8", "Swift.Int16", "Swift.UInt16",
                    "Swift.Int32", "Swift.UInt32"].contains(result)
        }
    }

    internal static func resultFitsInWord(_ instruction: Instruction) -> Bool {
        guard let callee = calleeName(of: instruction), resultFitsInWord(callee) else { return false }
        if splitSignature(callee) != nil || callee.hasPrefix("getEnumTag value witness for ")
            || callee.hasPrefix("getEnumTagSinglePayload value witness for ") { return true }
        return hasNamedABIContract(instruction)
    }

    /// Each value witness function's parameter count
    /// (swift/include/swift/ABI/ValueWitness.def), by the slot name a
    /// call through it is named with.
    static let valueWitnessArity: [String: Int] = [
        "initializeBufferWithCopyOfBuffer": 3, "destroy": 2, "initializeWithCopy": 3,
        "assignWithCopy": 3, "initializeWithTake": 3, "assignWithTake": 3,
        "getEnumTagSinglePayload": 3, "storeEnumTagSinglePayload": 4,
        "getEnumTag": 2, "destructiveProjectEnumData": 2, "destructiveInjectEnumTag": 3,
    ]

    /// The value witnesses that return nothing
    /// (swift/include/swift/ABI/ValueWitness.def): every other function
    /// slot returns the destination or a tag in x0.
    static let voidValueWitnesses: Set<String> = [
        "destroy", "storeEnumTagSinglePayload", "destructiveProjectEnumData", "destructiveInjectEnumTag",
    ]

    /// A call named `<slot> value witness for <type>` whose witness returns
    /// nothing: x0 after it is whatever the witness last computed.
    static func isVoidValueWitness(_ callee: String) -> Bool {
        guard let range = callee.range(of: " value witness for ") else { return false }
        return voidValueWitnesses.contains(String(callee[..<range.lowerBound]))
    }

    /// `Module.name.unsafeMutableAddressor : Type`: the addressor of a global
    /// variable, which takes no parameters and no self, so x0 and x20 at the
    /// call are only what the caller left there. Exactly two components: a
    /// member's addressor (`Module.Type.name…`) can take self.
    static func isGlobalVariableAddressor(_ callee: String) -> Bool {
        // By bytes: this runs on every call, and `range(of:)` bridges to Foundation.
        let bytes = Array(callee.utf8)
        guard let colon = bytes.indices.dropLast(2).first(where: {
            bytes[$0] == 0x20 && bytes[$0 + 1] == 0x3a && bytes[$0 + 2] == 0x20
        }) else { return false }
        let parts = String(decoding: bytes[..<colon], as: UTF8.self).split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 3 && parts[2] == "unsafeMutableAddressor"
            && parts[..<2].allSatisfy { part in
                !part.isEmpty && part.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
            }
    }

    /// `Module.Type.name.unsafeMutableAddressor : Type`: the mutable
    /// addressor of a variable that is a member of a type. A static stored
    /// property's is lowered as a global's and takes no parameter and no
    /// self, and it is mangled as an instance property's own
    /// `unsafeMutableAddress` accessor is, which takes `self`
    /// (swift/lib/SIL/IR/SILDeclRef.cpp, `Kind::GlobalAccessor`:
    /// `mangleAccessorEntity(AccessorKind::MutableAddress, …, /*isStatic*/
    /// false, …)`): the name does not say which. Not a subscript's, which
    /// takes its indices, and not a global's (`isGlobalVariableAddressor`).
    static func isMemberVariableAddressor(_ callee: String) -> Bool {
        // By bytes, as `isGlobalVariableAddressor`: this runs on every call.
        let bytes = Array(callee.utf8)
        guard let colon = bytes.indices.dropLast(2).first(where: {
            bytes[$0] == 0x20 && bytes[$0 + 1] == 0x3a && bytes[$0 + 2] == 0x20
        }) else { return false }
        var path = String(decoding: bytes[..<colon], as: UTF8.self)[...]
        // An extension's module is not part of the member's path.
        if path.hasPrefix("(extension in "), let close = path.range(of: "):") { path = path[close.upperBound...] }
        let parts = path.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count >= 4 && parts[parts.count - 1] == "unsafeMutableAddressor"
            && parts[parts.count - 2] != "subscript"
            && parts.dropLast().allSatisfy { part in
                !part.isEmpty && part.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
            }
    }

    /// `_Z`, an optional `L` (internal linkage), an optional `St`
    /// (`std::`), one source name (its length, then that many bytes), and
    /// the parameter list `v`: a free function that takes nothing. A
    /// nested name (`_ZN3Foo3barEv`) is declined, because a static member
    /// takes nothing where an instance method takes `this`, and the
    /// mangling does not say which; so is a template, a special name and
    /// anything else this does not parse whole.
    static func isItaniumFreeFunctionTakingNothing(_ callee: String) -> Bool {
        var bytes = Substring(callee).utf8[...]
        guard bytes.starts(with: "_Z".utf8) else { return false }
        bytes = bytes.dropFirst(2)
        if bytes.first == UInt8(ascii: "L") { bytes = bytes.dropFirst() }
        if bytes.starts(with: "St".utf8) { bytes = bytes.dropFirst(2) }
        var length = 0
        var digits = 0
        while let byte = bytes.first, byte >= UInt8(ascii: "0"), byte <= UInt8(ascii: "9") {
            guard digits < 4, !(digits == 0 && byte == UInt8(ascii: "0")) else { return false }
            length = length * 10 + Int(byte - UInt8(ascii: "0"))
            digits += 1
            bytes = bytes.dropFirst()
        }
        guard length > 0, bytes.count == length + 1 else { return false }
        let name = bytes.prefix(length)
        guard name.allSatisfy({ byte in
            byte == UInt8(ascii: "_") || (byte | 0x20 >= UInt8(ascii: "a") && byte | 0x20 <= UInt8(ascii: "z"))
                || (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9"))
        }) else { return false }
        return bytes.last == UInt8(ascii: "v")
    }

    /// Arity supplied by a language-level entity rather than a library spelling.
    internal static func knownLanguageArity(of callee: String) -> Int? {
        // An Itanium-mangled free function whose parameter list is `v`
        // takes nothing: `_ZSt9terminatev` is `std::terminate()`, and a
        // stale x0 printed as its argument.
        if isItaniumFreeFunctionTakingNothing(callee) { return 0 }
        // A C++ declaration whose parameters are all integers, pointers
        // or references, and whose `this` is known, says how many
        // registers it takes: `Owned::~Owned()` takes `this`, which a
        // body that never reads it had lost.
        if let arity = ItaniumName.integerArity(of: callee) { return arity }
        // `() -> WitnessTable` (swift/lib/IRGen/GenDecl.cpp:6384,
        // `FunctionType::get(WitnessTablePtrTy, false)`). A stale x0 used
        // to print as its argument, often a whole unrelated call.
        if callee.hasPrefix("lazy protocol witness table accessor for ") { return 0 }
        // `MetadataResponse (MetadataRequest, …)`: the request, then the
        // type's key generic arguments, up to three directly and past
        // three one pointer to them all (swift/lib/IRGen/MetadataRequest.cpp,
        // `NumDirectGenericTypeMetadataAccessFunctionArgs`). A system
        // library's accessor took whatever x1-x7 held:
        // `type metadata accessor for Swift.MainActor(0, arg1, arg2)`,
        // `type metadata accessor for Swift.Optional(0, ?, arg2, arg3, arg4)`.
        let accessorPrefix = "type metadata accessor for "
        if callee.hasPrefix(accessorPrefix),
           let keyArguments = SDKMetadataAccessors.keyArguments[String(callee.dropFirst(accessorPrefix.count))] {
            return 1 + (keyArguments <= 3 ? keyArguments : 1)
        }
        // A value witness has its ABI signature whatever the type
        // (swift/include/swift/ABI/ValueWitness.def): `destroy(T *,
        // Self)`, `initializeWithCopy(T *dest, T *src, Self)`. Laid out
        // positionally, `destroy value witness for X` read three
        // registers, or one where the metadata had gone unnamed.
        if let range = callee.range(of: " value witness for "),
           let arity = valueWitnessArity[String(callee[..<range.lowerBound])] {
            return arity
        }
        if isGlobalVariableAddressor(callee) { return 0 }
        return nil
    }

    /// A named declaration applies only to its verified provider. A body that
    /// preserves the Swift error register supplies no source signature.
    internal static func knownCArity(of callee: String, namedABIContract: Bool) -> Int? {
        namedABIContract ? knownCArity(of: callee) : knownLanguageArity(of: callee)
    }

    internal static func hasNamedABIContract(_ instruction: Instruction) -> Bool {
        guard instruction.hasABIBindingEvidence else { return false }
        guard let callee = calleeName(of: instruction) else { return false }
        return isARCReferenceHelper(callee) ? instruction.facts.arcIdentityContract : instruction.facts.namedABIContract
    }

    static func knownCArity(of callee: String) -> Int? {
        switch callee {
        case "abort", "__stack_chk_fail", "objc_autoreleasePoolPush", "objc_exception_rethrow",
             // sys/errno.h:80, pthread/pthread.h:539, _stdlib.h:287,
             // dispatch/group.h:60, objc/objc-exception.h:56 and :60: all
             // `(void)`. Each printed a stale x0 as its argument.
             "__error", "pthread_main_np", "arc4random", "dispatch_group_create",
             "objc_end_catch", "objc_terminate",
             // swift/include/swift/Runtime/Concurrency.h:1165,
             // `SerialExecutorRef (void)`.
             "swift_task_getMainExecutor",
             // The stack probe takes the size in x9 (a dynamic allocation)
             // or x15 (a fixed frame), never in an argument register:
             // `mov x9, x8; blr x16` read `__chkstk_darwin(r0)`.
             "__chkstk_darwin":
            return 0
        case "objc_opt_class", "objc_opt_self", "objc_alloc", "objc_allocWithZone",
             "objc_alloc_init", "objc_opt_new", "objc_retain", "objc_release",
             "objc_autorelease", "objc_retainAutorelease",
             "objc_retainAutoreleasedReturnValue", "objc_claimAutoreleasedReturnValue",
             "objc_autoreleaseReturnValue", "objc_autoreleasePoolPop",
             "objc_sync_enter", "objc_sync_exit", "objc_begin_catch",
             "objc_retainBlock", "_Block_copy", "free",
             // _stdlib.h:165, `void exit(int)`.
             "exit",
             // swift/include/swift/Runtime/ObjCBridge.h:50, `id (id *)`.
             "objc_loadWeakRetained",
             // swift/include/swift/Runtime/Concurrency.h: `void *(size_t)`
             // and `void (void *)`.
             "swift_task_alloc", "swift_task_dealloc",
             // swift/include/swift/Runtime/HeapObject.h: one object each.
             "swift_retain", "swift_release", "swift_bridgeObjectRetain", "swift_bridgeObjectRelease",
             "swift_unknownObjectRetain", "swift_unknownObjectRelease", "swift_errorRetain", "swift_errorRelease",
             "swift_unknownObjectWeakLoadStrong",
             // swift/include/swift/Runtime/Casting.h:231 and Metadata.h:562:
             // the object, or the class, alone.
             "swift_getObjectType", "swift_getObjCClassMetadata",
             // swift/include/swift/Runtime/HeapObject.h:211, 505, 627, 641 and
             // 883: one reference or object each.
             "swift_setDeallocating", "swift_unownedRetainStrong", "swift_weakLoadStrong", "swift_weakDestroy",
             "swift_unknownObjectWeakDestroy",
             // malloc/_malloc.h:56, `void *(size_t)`; objc/runtime.h:1526,
             // `void (id)`; CFBase.h:781, `void (CFTypeRef)`. With nothing
             // tracked each read `malloc()`, a call that takes nothing.
             "malloc", "objc_enumerationMutation", "CFRelease",
             // malloc/malloc.h:461, Block.h:34, ObjCBridge.h:49 and
             // os/lock.h:158: one pointer each.
             "malloc_size", "_Block_release", "objc_destroyWeak", "os_unfair_lock_unlock",
             // swift/include/swift/Runtime/HeapObject.h:249 and :260, one
             // object or its bits; Exclusivity.h:46, `void (ValueBuffer *)`;
             // unwind_itanium.h:61, `void (_Unwind_Exception *)`. With
             // nothing tracked each read as a call that takes nothing
             // (GoodLinks: 3,729 `isUniquelyReferenced_nonNull_native()`).
             // swift/include/swift/Runtime/HeapObject.h:108, 472 and 476, and
             // Metadata.h:839: one type, object or instance type each.
             "swift_allocBox", "swift_unownedRetain", "swift_unownedRelease", "swift_getMetatypeMetadata",
             "swift_isUniquelyReferenced_nonNull_native", "swift_isUniquelyReferencedNonObjC_nonNull_bridgeObject",
             "swift_endAccess", "_Unwind_Resume",
             // swift/include/swift/Runtime/Concurrency.h:1100-1101, `void
             // (ContinuationAsyncContext *)`: the continuation's context,
             // and nothing in x22. `add x0, x22, #0x10; b
             // swift_continuation_await` read `swift_continuation_await()`.
             "swift_continuation_await":
            return 1
        case "objc_opt_isKindOfClass", "objc_opt_respondsToSelector",
             "objc_storeStrong", "objc_storeWeak", "objc_initWeak",
             "os_log_type_enabled", "objc_sync_wait",
             // swift/include/swift/Runtime/ObjCBridge.h:46-47, `void (id *, id *)`.
             "objc_moveWeak", "objc_copyWeak",
             // swift/include/swift/Runtime/Metadata.h:350, `(MetadataRequest,
             // const Metadata *)`, and Concurrency.h:1116, `void (AsyncTask *,
             // SwiftError *)`.
             "swift_checkMetadataState", "swift_continuation_throwingResumeWithError",
             // swift/include/swift/Runtime/HeapObject.h:75, 86, 610, 618, 811
             // and 830, `(metadata, object)` or `(ref, value)`, and Enum.h:155,
             // `(value, enumType)`.
             "swift_initStackObject", "swift_initStaticObject", "swift_weakInit", "swift_weakAssign",
             "swift_unknownObjectWeakInit", "swift_unknownObjectWeakAssign", "swift_getEnumCaseMultiPayload",
             // _strings.h:75, `void (void *, size_t)`; dispatch/queue.h:248
             // and :323, `void (dispatch_queue_t, dispatch_block_t)`;
             // swift/include/swift/Runtime/Metadata.h:1044, `(pattern,
             // arguments)`, and Heap.h:34, `void *(size_t bytes, size_t
             // alignMask)`.
             "bzero", "dispatch_async", "dispatch_sync", "swift_getKeyPath", "swift_slowAlloc",
             // swift/include/swift/Runtime/Casting.h:56 and :244, `(object or
             // type, class or protocol)`; Concurrency.h:1191, one
             // SerialExecutorRef, which is two words (ABI/Executor.h:59-60);
             // sqlite3.h:5668 and :5674, `(sqlite3_stmt *, int)`;
             // objc/runtime.h:1669, `(id, const void *)`; dispatch/once.h:74,
             // `(dispatch_once_t *, dispatch_block_t)`.
             "swift_dynamicCastClass", "swift_conformsToProtocol", "swift_task_isCurrentExecutor",
             "sqlite3_column_type", "sqlite3_column_int64", "objc_getAssociatedObject", "dispatch_once",
             // swift/include/swift/Runtime/HeapObject.h:152, 205, 684 and
             // 748, `(object, n)`; Casting.h:86, `(object, class)`;
             // Metadata.h:229, `(request, descriptor)`; Heap.h:44,
             // `(bytes, typeId)`.
             "swift_retain_n", "swift_release_n", "swift_bridgeObjectRetain_n", "swift_bridgeObjectRelease_n",
             "swift_dynamicCastObjCClass", "swift_getSingletonMetadata", "swift_coroFrameAlloc":
            return 2
        case "memcpy", "memmove", "memset",
             // swift/include/swift/Runtime/RuntimeFunctions.def
             "swift_arrayDestroy",
             // swift/include/swift/Runtime/Metadata.h:369, `(conformance,
             // type, instantiationArgs)`, and stdlib/public/runtime/
             // MetadataLookup.cpp:3237, `(arguments, descriptor, index)`.
             "swift_getWitnessTable", "swift_getOpaqueTypeConformance2",
             // swift/include/swift/Runtime/HeapObject.h:65, 296 and 331,
             // `(metadata or object, size, alignment mask)`; Enum.h:161,
             // `(value, enumType, whichCase)`; Error.h:63, `(errorObject,
             // scratch, out)`.
             "swift_allocObject", "swift_deallocObject", "swift_deallocClassInstance",
             "swift_storeEnumTagMultiPayload", "swift_getErrorValue",
             // swift/include/swift/Runtime/Once.h:33, `(predicate, fn,
             // context)`, and Heap.h:49, `void (void *ptr, size_t bytes,
             // size_t alignMask)`.
             "swift_once", "swift_slowDealloc",
             // _string.h:74, `(const void *, int, size_t)`.
             "memchr",
             // swift/include/swift/Runtime/Metadata.h:280, `(request,
             // arguments, descriptor)`.
             // swift/include/swift/Runtime/Metadata.h:307, `(description,
             // arguments, pattern)`, and :832, `(metadata, method,
             // description)`.
             "swift_allocateGenericClassMetadata", "swift_lookUpClassMethod",
             "swift_getGenericMetadata",
             // secure/_string.h:170-182: the fortified form of a function
             // takes that function's arguments and then the destination's
             // object size. `strcpy`, `stpcpy` and `strcat` take two.
             "__strcpy_chk", "__stpcpy_chk", "__strcat_chk":
            return 3
        case "swift_arrayInitWithCopy", "swift_arrayInitWithTakeFrontToBack", "swift_arrayInitWithTakeBackToFront",
             // swift/include/swift/Runtime/Exclusivity.h:40, `(pointer,
             // buffer, flags, pc)`; Error.h:40, `(type, conformance, value,
             // isTake)`; Enum.h:99, `(value, emptyCases, payloadType,
             // getTag)`.
             // swift/include/swift/Runtime/Metadata.h:329, `(description,
             // arguments, pattern, extraDataSize)`, and stdlib/public/runtime/
             // MetadataLookup.cpp:2735, `(typeNameStart, typeNameLength,
             // context, genericArgs)`.
             "swift_allocateGenericValueMetadata", "swift_getTypeByMangledNameInContext2",
             "swift_beginAccess", "swift_allocError", "swift_getEnumTagSinglePayloadGeneric",
             // secure/_string.h:39-77 and :140-188: three arguments and
             // the destination's object size.
             "__memcpy_chk", "__memmove_chk", "__memset_chk", "__strncpy_chk", "__stpncpy_chk",
             "__strncat_chk", "__strlcpy_chk", "__strlcat_chk",
             // compiler-rt/lib/builtins/divti3.c, udivti3.c, modti3.c and
             // umodti3.c: `(ti_int a, ti_int b)`, two 128-bit integers in
             // x0:x1 and x2:x3. Swift's `dividingFullWidth` calls them.
             "__divti3", "__udivti3", "__modti3", "__umodti3",
             // swift/include/swift/Runtime/Concurrency.h:506-510: the async
             // let, its result buffer, the resume function and a temporary
             // context. The caller's context is the `SWIFT_ASYNC_CONTEXT`
             // parameter, which travels in x22 and is not in the count. With
             // the resume function set on two paths the call read `await
             // swift_asyncLet_finish()`, and with it known `(?, ?, <resume>)`.
             "swift_asyncLet_finish",
             // Concurrency.h:431-435 and :465-470, the same four for the
             // get: `await swift_asyncLet_get_throwing(?, ?, <resume>)`
             // left out the child context in x3.
             "swift_asyncLet_get", "swift_asyncLet_get_throwing":
            return 4
        // swift/include/swift/Runtime/Metadata.h:690: `(self, flags,
        // numFields, fieldTypes, fieldOffsets)`; Metadata.h:388, `(request,
        // wtable, conformingType, reqBase, assocType)`; Concurrency.h:54,
        // `(flags, options, futureResultType, closureEntry, closureContext)`.
        case "swift_initStructMetadata", "swift_getAssociatedTypeWitness", "swift_task_create",
             // stdlib/public/runtime/MetadataLookup.cpp:2804, `(metadataState,
             // typeNameStart, typeNameLength, context, genericArgs)`.
             "swift_getTypeByMangledNameInContextInMetadataState2",
             // swift/include/swift/Runtime/Casting.h:42 and :72,
             // Metadata.h:412, 636 and 789, Enum.h:122, and
             // stdlib/public/stubs/Assert.cpp:103: five parameters each.
             "swift_dynamicCast", "swift_dynamicCastClassUnconditional", "swift_getAssociatedConformanceWitness",
             "swift_getTupleTypeMetadata2", "swift_initClassMetadata2", "swift_storeEnumTagSinglePayloadGeneric",
             "_swift_stdlib_reportUnimplementedInitializer",
             // secure/_string.h:82-85: `memccpy`'s four and the object size.
             "__memccpy_chk":
            return 5
        // swift/include/swift/Runtime/Concurrency.h:1238: `(file,
        // fileLength, fileIsASCII, line, executor)`, the executor two words.
        case "swift_task_reportUnexpectedExecutor",
             // swift/include/swift/Runtime/HeapObject.h:273, `(object,
             // filename, filenameLength, line, column, type)`.
             "swift_isEscapingClosureAtFileLocation":
            return 6
        // swift/include/swift/Runtime/Error.h:128: the error, the file name's
        // start and length, whether it is ASCII, and the line of the `try!`.
        case "swift_unexpectedError":
            return 5
        default:
            // The formatted-emit os_log helpers: (dso, log, type, format, buf, size).
            if callee.hasPrefix("_os_log"), callee.hasSuffix("_impl") { return 6 }
            if let arity = knownLanguageArity(of: callee) { return arity }
            // Historical prefix match: some selectors resolve as
            // `objc_opt_isKindOfClass` with a trailing disambiguator.
            if callee.hasPrefix("objc_opt_isKindOfClass") { return 2 }
            // A C function the SDK declares with only integer and pointer
            // parameters (`SDKCPrototypes`, generated from the headers).
            if let prototype = cPrototype(of: callee), !prototype.isVariadic,
               prototype.parameters.allSatisfy({ cIntegerParameterTypes[$0] != nil }) {
                return prototype.parameters.count
            }
            return nil
        }
    }

    /// The SDK's declaration of a C function (`SDKCPrototypes`): what it
    /// returns (`v`, `i`, `f`, `d`, `s` for a value no one register holds,
    /// `x` unclassified) and each parameter's register bank (`i`, `f`, `d`,
    /// `D<n>`/`F<n>` for an HFA of `n` doubles or floats, or `s` for any
    /// other struct or an unclassified type).
    struct CPrototype: Equatable {
        let result: Character
        /// The declared type of an integer result narrower than a register
        /// (`int atoi`: `Swift.Int32`), nil for any other. The callee
        /// defines only those low bits of x0.
        let resultType: String?
        let parameters: [String]
        let isVariadic: Bool

        init(result: Character, resultType: String? = nil, parameters: [String], isVariadic: Bool) {
            self.result = result
            self.resultType = resultType
            self.parameters = parameters
            self.isVariadic = isVariadic
        }
    }

    /// The integer parameter codes of `SDKCPrototypes` and the type each is
    /// read at: `i` a register (a long, a pointer or an enum), and the
    /// narrow C integers, which a caller may leave junk above: `close(-1)`
    /// read `close(0xffffffff)`.
    static let cIntegerParameterTypes: [String: String] = [
        "i": "Swift.Int", "w": "Swift.Int32", "u": "Swift.UInt32", "h": "Swift.Int16", "H": "Swift.UInt16",
        "b": "Swift.Int8", "B": "Swift.UInt8", "z": "Swift.Bool",
    ]

    static func cPrototype(of callee: String) -> CPrototype? {
        guard let entry = SDKCPrototypes.entry(callee) ?? SwiftRuntimeSignatures.table[callee]
                ?? SwiftIntrinsicSignatures.table[callee],
              let declared = entry.first else { return nil }
        // A narrow integer result is still one integer register; its width
        // is a separate fact (`resultType`).
        let resultType = declared == "i" ? nil : cIntegerParameterTypes[String(declared)]
        let result: Character = resultType == nil ? declared : "i"
        var body = Substring(entry.dropFirst(2))
        let isVariadic = body.hasSuffix("...")
        if isVariadic { body = body.dropLast(3) }
        var parameters: [String] = []
        var index = body.startIndex
        while index < body.endIndex {
            var token = String(body[index])
            index = body.index(after: index)
            // An HFA's bank is followed by its member count.
            if token == "D" || token == "F", index < body.endIndex, body[index].isNumber {
                token.append(body[index])
                index = body.index(after: index)
            }
            parameters.append(token)
        }
        return CPrototype(result: result, resultType: resultType, parameters: parameters, isVariadic: isVariadic)
    }

    internal static func cPrototype(of callee: String, namedABIContract: Bool) -> CPrototype? {
        namedABIContract ? cPrototype(of: callee) : nil
    }

    /// Checked-cast / safe-category helpers whose result IS one of their
    /// arguments — the object being cast — by that argument's index. Unwrapping
    /// them is faithful (the helper returns its operand unchanged) and mirrors the
    /// ARC identity unwrap, so a checked cast doesn't bury the value it wraps.
    /// These are pervasive in Apple's accessibility bundles, where nearly every
    /// cross-type access goes through one.
    static func castPassthroughIndex(of callee: String) -> Int? {
        switch callee {
        // (targetClass, value, shouldAssert, outError) — the value is argument 1.
        case "__UIAccessibilityCastAsClass", "__UIAccessibilityCastAsSafeCategory":
            return 1
        default:
            return nil
        }
    }

    /// Low-level retain/release/exclusivity bookkeeping — hidden by default so
    /// the program logic stands out.
    static func isRuntimeNoise(_ insn: Instruction) -> Bool {
        guard let callee = calleeName(of: insn) else { return false }
        // Hiding a call says it is the runtime's bookkeeping. The name
        // says that only for the library's own function: an ARC entry
        // point by its identity contract, anything else by its binding.
        // An in-image `swift_endAccess` that wrote a field was hidden.
        let bound = isARCReferenceHelper(callee) ? insn.facts.arcIdentityContract : insn.facts.namedABIContract
        // A release that can run a deinit is a statement (O02-b).
        return bound && isRuntimeNoise(callee) && !insn.facts.releasesStackObject
    }

    static func isRuntimeNoise(_ callee: String) -> Bool {
        let prefixes = [
            "swift_retain", "swift_release", "swift_bridgeObjectRetain",
            "swift_bridgeObjectRelease", "swift_beginAccess", "swift_endAccess",
            "objc_retain", "objc_release", "swift_isUniquelyReferenced",
            "__chkstk", "swift_unknownObjectRetain", "swift_unknownObjectRelease",
            // The autorelease family brackets almost every ObjC call that
            // returns an object; left in, it drowns out the actual sends.
            "objc_autorelease", "objc_claimAutoreleasedReturnValue",
            "objc_retainAutorelease", "objc_retainAutoreleasedReturnValue",
            "objc_unsafeClaimAutoreleasedReturnValue",
            // Async context bookkeeping: every await allocates the callee's
            // context before the call and frees it in the resume funclet. It is
            // the lowering of the call, not a statement of the source.
            "swift_task_alloc", "swift_task_dealloc",
        ]
        // Matched by prefix for the register-specific and `_n` variants
        // (`objc_retain_x19`, `swift_retain_n`), which also reached names
        // that are statements: an `@autoreleasepool`'s push and pop (an
        // `objc_autorelease` prefix), and `objc_retainBlock`, which returns
        // the block's heap copy rather than its argument. Hidden, a pool's
        // scope vanished and a block-returning method read `return ?`.
        if notRuntimeNoise.contains(callee) { return false }
        return prefixes.contains { callee.hasPrefix($0) }
    }

    private static let notRuntimeNoise: Set<String> = [
        "objc_autoreleasePoolPush", "objc_autoreleasePoolPop", "objc_retainBlock",
    ]

    /// Shared by IR transfer and expression rendering. Swift's runtime ABI
    /// marks these retain results FirstParamReturned; queries and releases
    /// are deliberately absent. Cache the exact-name set once for both users.
    private static let argumentIdentityRuntimeCallees: Set<String> = [
        "swift_retain", "swift_retain_n", "swift_nonatomic_retain",
        "swift_bridgeObjectRetain", "swift_bridgeObjectRetain_n",
        "swift_unknownObjectRetain", "swift_unknownObjectRetain_n",
        "objc_retain", "objc_autorelease", "objc_retainAutorelease",
        "objc_retainAutoreleasedReturnValue", "objc_claimAutoreleasedReturnValue",
        "objc_unsafeClaimAutoreleasedReturnValue", "objc_retainAutoreleaseReturnValue",
        "objc_autoreleaseReturnValue",
    ]

    /// Runtime calls that return their (first) argument unchanged: the retain
    /// and autorelease family. Only these may be read through as their
    /// argument. The rest of `isRuntimeNoise` returns nothing (`swift_release`,
    /// `swift_beginAccess`) or something else entirely: `swift_task_alloc`
    /// returns fresh memory, and `swift_isUniquelyReferenced*` a Bool (the
    /// object's strong refcount is exactly one). Read through, the uniqueness
    /// check rendered `return self.storage` for a `-> Bool` CoW method.
    static func returnsItsArgument(_ callee: String) -> Bool {
        guard let name = arcRuntimeName(callee) else { return false }
        return argumentIdentityRuntimeNames.contains(name)
    }

    /// Whether a callee's name is a class's destroying destructor, the
    /// entity that demangles as a bare `M.C.deinit`. It takes the object
    /// in x20 and returns the same object for its caller to deallocate or
    /// to go on destroying (SILGenDestructor.cpp, emitDestroyingDestructor:
    /// `-> @owned Builtin.NativeObject`). The deallocating entry
    /// (`__deallocating_deinit`) and an isolated one return nothing. A
    /// name with words before it (a merged body, a specialization, an
    /// `@objc` thunk) is some other function, and so is a method spelled
    /// `deinit`, whose signature has spaces of its own.
    static func isDestroyingDeinit(_ callee: String) -> Bool {
        callee.hasSuffix(".deinit") && !callee.prefix(while: { $0 != "<" }).contains(" ")
    }

    // Shared immutable storage: the per-call contract checks do not rebuild a
    // Set, or hash a long unrelated Swift signature, on each tracer visit.
    private static let argumentIdentityRuntimeNames: Set<String> = [
        "swift_retain", "swift_retain_n", "swift_nonatomic_retain",
        "swift_bridgeObjectRetain", "swift_bridgeObjectRetain_n",
        "swift_unknownObjectRetain", "swift_unknownObjectRetain_n",
        "objc_retain", "objc_autorelease", "objc_retainAutorelease",
        "objc_retainAutoreleasedReturnValue", "objc_claimAutoreleasedReturnValue",
        "objc_unsafeClaimAutoreleasedReturnValue", "objc_retainAutoreleaseReturnValue",
        "objc_autoreleaseReturnValue",
    ]

    private static func arcRuntimeName(_ callee: String) -> String? {
        guard callee.hasPrefix("swift_") || callee.hasPrefix("objc_")
                || callee.hasPrefix("_swift_") || callee.hasPrefix("_objc_") else { return nil }
        return callee.hasPrefix("_") ? String(callee.dropFirst()) : callee
    }

    /// Names whose retain/autorelease ABI needs proof of the runtime provider.
    /// A local definition or a different library may use the same spelling.
    static func isARCReferenceHelper(_ callee: String) -> Bool {
        guard let name = arcRuntimeName(callee) else { return false }
        return argumentIdentityRuntimeNames.contains(name) || ValueTracer.retainedRegister(name) != nil
    }

    /// `swift_isUniquelyReferenced*`: the lowering of `isKnownUniquelyReferenced`
    /// (`Builtin.isUnique`), a Bool over its object argument.
    static func isUniquenessCheck(_ callee: String) -> Bool {
        let name = callee.hasPrefix("_") ? String(callee.dropFirst()) : callee
        return name.hasPrefix("swift_isUniquelyReferenced")
    }

    // MARK: - Implicit generic plumbing

    /// A call whose *entire* purpose is the compiler's generic machinery — type
    /// metadata, protocol witness tables, mangled-name instantiation, and the
    /// `outlined` value-witness helpers. None of these appear in Swift source;
    /// the compiler inserts them to carry `<T>`/conformances across a call. When
    /// one surfaces as its own statement (its result unconsumed), hide it — it is
    /// scaffolding, not logic.
    ///
    /// Deliberately kept OUT of `isRuntimeNoise`: that predicate also drives the
    /// value tracer's "a call that returns its argument" unwrap in `Disassembler`,
    /// and a metadata accessor does not return its argument. This one is
    /// presentation-only.
    /// Compiler-made helpers that write a value: the outlined copies of an
    /// address-only value, called as (source, destination, metadata…) and
    /// returning the destination (swift/lib/IRGen/Outlining.cpp,
    /// `getOrCreateOutlinedCopyAddrHelperFunction`), an outlined enum tag
    /// store, and the existential assignment (swift/lib/IRGen/
    /// GenExistential.cpp). Each is the source's `a = b` or its copy into
    /// a result, so it is a statement, never scaffolding: hidden, a setter
    /// rendered as an empty leaf.
    static func isStoreHelper(_ callee: String) -> Bool {
        let name = callee.hasPrefix("merged ") ? String(callee.dropFirst("merged ".count)) : callee
        return ["outlined init with copy of ", "outlined init with take of ",
                "outlined assign with copy of ", "outlined assign with take of ",
                "outlined enum tag store of ", "__swift_assign_boxed_opaque_existential",
        ].contains(where: name.hasPrefix)
    }

    static func isBoxedExistentialProjectionName(_ callee: String) -> Bool {
        callee.contains("project_boxed_opaque_existential")
    }

    static func isGenericPlumbingCallee(_ insn: Instruction) -> Bool {
        guard let callee = calleeName(of: insn) else { return false }
        return isGenericPlumbingCallee(callee, bodyProjectsBoxedExistential: insn.facts.bodyProjectsBoxedExistential)
    }

    static func isGenericPlumbingCallee(_ callee: String, bodyProjectsBoxedExistential: Bool) -> Bool {
        if isBoxedExistentialProjectionName(callee) && !bodyProjectsBoxedExistential { return false }
        return isGenericPlumbingCallee(callee)
    }

    static func isGenericPlumbingCallee(_ callee: String) -> Bool {
        if isStoreHelper(callee) { return false }
        let prefixes = [
            "outlined ",
            "type metadata accessor for ",
            "type metadata completion function for ",
            "type metadata instantiation function for ",
            "lazy protocol witness table accessor ",
            "lazy protocol witness table cache variable ",
            "protocol witness table accessor ",
            "associated type descriptor for ",
            "associated conformance descriptor for ",
            "demangling cache variable for ",
            "__swift_instantiateConcreteTypeFromMangledName",
            // A defaulted parameter is lowered to a call to its generator; the
            // source didn't write it, so as a statement it's scaffolding.
            "default argument ",
        ]
        if prefixes.contains(where: callee.hasPrefix) { return true }
        // The outlined `Any`/existential box ARC helpers (`__swift_project_/
        // destroy_/allocate_boxed_opaque_existential…`) are bookkeeping around a
        // boxed value, with no source-level statement of their own.
        if callee.contains("boxed_opaque_existential") { return true }
        return genericPlumbingRuntimeNames.contains(where: callee.hasPrefix)
    }

    /// A rendered argument that is implicit generic plumbing rather than a source
    /// value: a type-metadata reference, a witness table, or a mangled-name type
    /// instantiation. In the Swift calling convention these are passed *after* the
    /// formal value arguments, so `strippingGenericPlumbing` only drops a trailing
    /// run of them — a metadata argument with real values after it (e.g. the type
    /// operand of `swift_allocObject`) is left untouched.
    static func isGenericPlumbingArgument(_ argument: String) -> Bool {
        let prefixes = [
            "type metadata accessor for ",
            "type metadata for ",
            "type metadata pattern for ",
            "protocol witness table for ",
            "protocol witness table accessor ",
            "lazy protocol witness table accessor ",
            "lazy protocol witness table cache variable ",
            "associated type witness table accessor ",
            "demangling cache variable for ",
            "__swift_instantiateConcreteTypeFromMangledName",
        ]
        if prefixes.contains(where: argument.hasPrefix) { return true }
        return genericPlumbingRuntimeNames.contains(where: argument.hasPrefix)
    }

    /// Runtime entry points (from the compiler's `RuntimeFunctions.def`) that
    /// only fetch or instantiate metadata / witness tables — implicit plumbing
    /// whether they appear as a statement or an argument.
    private static let genericPlumbingRuntimeNames = [
        "swift_getWitnessTable", "swift_getWitnessTableRelative",
        "swift_getAssociatedTypeWitness", "swift_getAssociatedTypeWitnessRelative",
        "swift_getAssociatedConformanceWitness",
        "swift_getGenericMetadata", "swift_getSingletonMetadata",
        "swift_getTypeByMangledNameInContext", "swift_getTypeByMangledNameInContextInMetadataState",
        "swift_getOpaqueTypeMetadata", "swift_getOpaqueTypeConformance",
        "swift_getMetatypeMetadata", "swift_getExistentialTypeMetadata",
        "swift_instantiateConcreteTypeFromMangledName",
        "__swift_instantiateConcreteTypeFromMangledName",
    ]

    /// A metadata reference as the source value it is when the callee's
    /// own parameter is a metatype: `type metadata for X` passed for a
    /// `T.Type` or `Any.Type` formal is the argument `X.self`. Metadata
    /// passed after the formals is plumbing and is stripped by spelling, so
    /// a formal left in that spelling was stripped with it:
    /// `describe(Box<Int>.self)` rendered `describe()`, a call with fewer
    /// arguments than it makes. Nil for any other parameter type, and for
    /// a value that is not one named type's metadata.
    static func sourceMetatypeArgument(_ rendered: String, parameterType: String) -> String? {
        guard parameterType.trimmingCharacters(in: .whitespaces).hasSuffix(".Type") else { return nil }
        let name: Substring
        if rendered.hasPrefix("type metadata for ") {
            name = rendered.dropFirst("type metadata for ".count)
        } else if rendered.hasPrefix("type metadata accessor for "), rendered.hasSuffix("()") {
            // A non-generic type's accessor takes nothing and returns that
            // type's metadata; a generic one takes arguments and is left.
            name = rendered.dropFirst("type metadata accessor for ".count).dropLast(2)
        } else {
            return nil
        }
        guard !name.isEmpty else { return nil }
        // `(any P).self`, `((Int) -> Int).self`: a spelling with a space
        // binds looser than the member access.
        let simple = !name.contains(" ") || (name.hasPrefix("(") && name.hasSuffix(")"))
        return simple ? "\(name).self" : "(\(name)).self"
    }

    /// Drop implicit-plumbing arguments, leaving the source-level values.
    ///
    /// Metadata and witness tables are passed *after* the formal arguments,
    /// so only a trailing run of them is removed: a metadata operand that
    /// precedes real arguments (e.g. the type operand of
    /// `swift_allocObject`) is preserved.
    ///
    /// A defaulted parameter is a formal the binary passes: the result of
    /// its generator. Dropped, `scale(_:by:)(arg0)` read as a call with one
    /// argument where x1 holds a second, and `load(fromByteOffset:as:)(self:
    /// ?, UInt8.self)` lost the offset from the front of its list. It stays
    /// in its place, as `default argument N` when the generator names the
    /// function called (`names`: the callee as demangled and as printed) and
    /// in full when it names another.
    static func strippingGenericPlumbing(_ arguments: [String], callee: String? = nil, calleeText: String? = nil) -> [String] {
        // A runtime entry is a C function: its type operand is an argument
        // it was written with, not a generic parameter passed after the
        // formals. Stripped, `swift_willThrowTypedImpl(r0, type metadata
        // for F3Errors.Coded, …)` read `swift_willThrowTypedImpl(r0)` and
        // `swift_arrayInitWithCopy(dest, src, n, T)` lost its element type.
        if let callee, isRuntimeEntry(callee) { return arguments }
        var kept = arguments
        for index in kept.indices {
            guard let generator = defaultArgumentGenerator(kept[index]) else { continue }
            let names = [callee, calleeText].compactMap { $0 }.flatMap { [$0, strippedCallee($0)] }
            if names.contains(where: { $0.hasSuffix(generator.function) }) {
                kept[index] = "default argument \(generator.index)"
            }
        }
        // A merged (`Tm`) function takes, after its first original's
        // formals, one argument for each constant its originals differ in.
        // Metadata there is such a constant, which the body reads as a
        // value: `sink(String)` and `sinkC(Character)` share a body that
        // boxes its argument with the metadata each passes in x2, and
        // both calls read `merged ….sink(?, ?)`.
        // `calleeText` is the statement up to the call's list, which may
        // open with a binding: `let r0 = merged ….sink`.
        if let callee, Disassembler.isMergedBody(callee) { return kept }
        if let calleeText, Disassembler.isMergedBody(calleeText) || calleeText.contains(" merged ") { return kept }
        while let last = kept.last, isGenericPlumbingArgument(last) { kept.removeLast() }
        return kept
    }

    /// The parts of a rendered call to a default-argument generator,
    /// `default argument 1 of M.scale(_:by:)()`: the parameter's index and
    /// the function it belongs to. The call's own list is whatever the
    /// argument registers held, since a generator's name gives it no
    /// signature (`…scale(_:by:)(arg0)`), and is not part of the name. Nil
    /// for any other text, the short form `default argument 1` among them.
    static func defaultArgumentGenerator(_ argument: String) -> (index: Int, function: Substring)? {
        let prefix = "default argument "
        guard argument.hasPrefix(prefix), argument.last == ")",
              let of = argument.range(of: " of "),
              let index = Int(argument[argument.index(argument.startIndex, offsetBy: prefix.count)..<of.lowerBound])
        else { return nil }
        var depth = 0
        var open = argument.endIndex
        for position in argument.indices.reversed() {
            if argument[position] == ")" { depth += 1 }
            if argument[position] == "(" {
                depth -= 1
                if depth == 0 { open = position; break }
            }
        }
        guard open > of.upperBound, open < argument.endIndex else { return nil }
        return (index, argument[of.upperBound..<open])
    }

    /// Whether a callee is one of the Swift runtime's C entry points, by
    /// the prefix every one of them carries (RuntimeFunctions.def).
    static func isRuntimeEntry(_ callee: String) -> Bool {
        callee.hasPrefix("swift_") && callee.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    /// The compact rendering of a Swift array-literal / varargs construction — a
    /// call to `_allocateUninitializedArray` (which returns an (array, buffer)
    /// pair the caller fills) or its `_finalizeUninitializedArray` handback. The
    /// elements box into the array's existential slots at ABI-specific offsets,
    /// too fragile to recover faithfully, so `[…]` shows the literal's presence
    /// without inventing its contents. Nil for any other callee.
    static func arrayLiteralPlaceholder(callee: String) -> String? {
        isArrayLiteralIntrinsic(callee, "_allocateUninitializedArray")
            || isArrayLiteralIntrinsic(callee, "_finalizeUninitializedArray")
            ? "[…]" : nil
    }

    /// Whether `callee` is the standard library's `intrinsic`
    /// (`_allocateUninitializedArray` or `_finalizeUninitializedArray`):
    /// `Swift.`'s own generic function, at the start of the printed name
    /// or after the space that ends a specialization clause (`generic
    /// specialization <Swift.Int> of Swift._allocate…`). No other module
    /// is named `Swift`, so no other function prints that way. A function
    /// whose name only contains the spelling is any function:
    /// `M.log_finalizeUninitializedArrayCount(x) &+ 5` read `return (arg0
    /// + 5)` with no call, the intrinsic's hand-back of its argument, and
    /// `use(M.my_allocateUninitializedArrayPool(3))` read `[…]`.
    static func isArrayLiteralIntrinsic(_ callee: String, _ intrinsic: String) -> Bool {
        guard let name = callee.range(of: "Swift.\(intrinsic)<") else { return false }
        return name.lowerBound == callee.startIndex || callee[callee.index(before: name.lowerBound)] == " "
    }

    /// Parse a Swift accessor's demangled name — `Module.Type.property.getter :
    /// ReturnType`, or the `.setter` form — into its property name and kind. Nil
    /// for any non-accessor name. Used to render a class's own vtable-dispatched
    /// getter/setter as `self.property` rather than a raw method call.
    static func swiftAccessorProperty(_ name: String) -> (property: String, isGetter: Bool)? {
        var base = name
        if let range = base.range(of: " : ") { base = String(base[..<range.lowerBound]) }
        if let range = base.range(of: " -> ") { base = String(base[..<range.lowerBound]) }
        let isGetter: Bool
        if base.hasSuffix(".getter") { isGetter = true; base = String(base.dropLast(7)) }
        else if base.hasSuffix(".setter") { isGetter = false; base = String(base.dropLast(7)) }
        else { return nil }
        guard let dot = base.lastIndex(of: ".") else { return nil }
        let property = String(base[base.index(after: dot)...])
        return property.isEmpty ? nil : (property, isGetter)
    }
}
