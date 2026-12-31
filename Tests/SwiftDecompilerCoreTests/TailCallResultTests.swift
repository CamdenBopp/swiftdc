import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A tail call ends a function with whatever its callee leaves in x0.
/// tailresult.c's `tr_pick` is `return tr_ext(9)` on every path, with no
/// signature in the image: `tr_ext(…)` then a bare `return` read as
/// returning nothing.

private func lines(_ path: String, _ name: String) async throws -> [String]? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName == name || $0.displayName.hasPrefix(name + "(") }, "\(name)")
    return function.renderStructured().components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
}

@Test func aTailCallOfAnUndeclaredCalleeDoesNotReturnNothingIfPresent() async throws {
    guard let pick = try await lines("Fixtures/Sample/libTailResult.dylib", "_tr_pick") else { return }
    let calls = pick.indices.filter { pick[$0] == "tr_ext(…)" }
    #expect(calls.count == 2, "\(pick)")
    for call in calls { #expect(pick[call + 1] == ControlFlowStructure.tailCallReturn, "\(pick)") }
    #expect(!pick.contains("return"), "\(pick)")
    #expect(ControlFlowStructure.tailCallReturn == "return // x0 = ?")
    // A tail call of a declared callee keeps the plain return: `free`
    // returns nothing.
    let drop = try #require(try await lines("Fixtures/Sample/libTailResult.dylib", "_tr_drop"))
    let free = try #require(drop.firstIndex { $0.hasPrefix("free(") }, "\(drop)")
    #expect(drop[free + 1] == "return", "\(drop)")
    // An ordinary `ret` after a call keeps what x0 holds.
    let note = try #require(try await lines("Fixtures/Sample/libTailResult.dylib", "_tr_note"))
    #expect(note.contains("return // x0 = 7"), "\(note)")
}

/// A function whose signature returns `()` returns nothing, whatever its
/// callee leaves in x0.
@Test func aTailCallInAFunctionWithASignatureKeepsItsReturnIfPresent() async throws {
    guard let relay = try await lines("Fixtures/Sample/libTailResultSwift.O.dylib", "TailResultSwift.relayNothing") else { return }
    for callee in ["tr_void(…)", "tr_other(…)"] {
        let call = try #require(relay.firstIndex(of: callee), "\(relay)")
        #expect(relay[call + 1] == "return", "\(relay)")
    }
    #expect(!relay.contains(ControlFlowStructure.tailCallReturn), "\(relay)")
}

/// A tail call the view hides has no line for the exit to follow:
/// `destroy value witness for LocalTypes.Holder` ends one path in a
/// hidden runtime helper.
@Test func aHiddenTailCallKeepsItsReturnIfPresent() async throws {
    guard let destroy = try await lines("Fixtures/Sample/libLocalTypes.dylib", "destroy value witness for LocalTypes.Holder") else { return }
    #expect(destroy.contains("return") && !destroy.contains(ControlFlowStructure.tailCallReturn), "\(destroy)")
}

/// `tr_length` is `return strlen(p)` on one path: the header declares a
/// result, so the exit does not return nothing.
@Test func aTailCallOfADeclaredValueDoesNotReturnNothingIfPresent() async throws {
    guard let length = try await lines("Fixtures/Sample/libTailResult.dylib", "_tr_length") else { return }
    let call = try #require(length.firstIndex { $0.hasPrefix("strlen(") }, "\(length)")
    #expect(length[call + 1] == ControlFlowStructure.tailCallReturn, "\(length)")
}

@Test func aTailCallMayReturnAValueUnlessSomethingSaysNot() {
    // Declared nowhere.
    #expect(ControlFlowStructure.resultMayBeAValue("tr_ext"))
    #expect(ControlFlowStructure.resultMayBeAValue("__swift_getEnumTagSinglePayload"))
    // An SDK prototype with a result, and one without.
    for name in ["strlen", "malloc", "getpid", "open", "fopen", "memcpy"] {
        #expect(ControlFlowStructure.resultMayBeAValue(name), "\(name)")
    }
    for name in ["free", "abort", "exit", "qsort", "bzero"] {
        #expect(!ControlFlowStructure.resultMayBeAValue(name), "\(name)")
    }
    // A known arity with no SDK prototype is a contract of its own, as
    // are a runtime entry point, an outlined helper, an unnamed function
    // and a Swift function that returns nothing.
    for name in ["__chkstk_darwin", "__stack_chk_fail", "swift_release", "swift_retain", "objc_release",
                 "OUTLINED_FUNCTION_3", "sub_1000", "M.f() -> ()"] {
        #expect(!ControlFlowStructure.resultMayBeAValue(name), "\(name)")
    }
}

/// tailvalue.swift: a tail call hands every result register of its callee
/// to the function's caller, so a callee that declares the function's own
/// result type returns it, whatever registers it is in.
private func tailValueBody(_ name: String, view: String) async throws -> [String]? {
    let path = "Fixtures/Sample/libTailValue.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("TailValue.\(name)") }, "\(name)")
    let text = view == "pseudo" ? function.renderPseudo() : function.renderStructured()
    return text.components(separatedBy: "\n").dropFirst().dropLast().map { $0.trimmingCharacters(in: .whitespaces) }
}

@Test func aTailCallReturnsAResultOfSeveralRegistersIfPresent() async throws {
    for view in ["structured", "pseudo"] {
        // A String is two words, an `Int?` a payload and a tag.
        guard let rep = try await tailValueBody("rep(", view: view) else { return }
        #expect(rep == ["return Swift.String.init(repeating:count:)(\"ab\", 3)"], "\(view) \(rep)")
        let maybe = try #require(try await tailValueBody("maybe(", view: view))
        #expect(maybe == ["return TailValue.find((arg0 + 6))"], "\(view) \(maybe)")
        // One register, as before.
        let twice = try #require(try await tailValueBody("twice(", view: view))
        #expect(twice == ["return TailValue.scale(arg0, 2)"], "\(view) \(twice)")
    }
}

/// A generic `T` prints the same in both signatures without proving the
/// same registers; `UInt` from an `Int` callee, or `String?` from a `String`
/// one, is not the same type. The call is not returned, and the function
/// still returns a value: `return ?` says so, where the call alone read as
/// a dropped result in a function that returns nothing. `()` is no result.
@Test func aTailCallOfAnUnprovenResultIsNotReturnedIfPresent() async throws {
    for view in ["structured", "pseudo"] {
        guard let pass = try await tailValueBody("pass<", view: view) else { return }
        #expect(pass == ["TailValue.hold<A>(arg0)", "return ?"], "\(view) \(pass)")
        let unsigned = try #require(try await tailValueBody("asUnsigned(", view: view))
        #expect(unsigned == ["TailValue.scale(arg0, 5)", "return ?"], "\(view) \(unsigned)")
        let optional = try #require(try await tailValueBody("labelOrNone(", view: view))
        #expect(optional == ["TailValue.label((arg0 + 1))", "return ?"], "\(view) \(optional)")
        let nothing = try #require(try await tailValueBody("relayNothing(", view: view))
        #expect(nothing == ["TailValue.note((arg0 + 4))"], "\(view) \(nothing)")
    }
}

/// The flat view, and so a body of one block in the structured view, says
/// the same after a tail call: `tr_relay` is `b tr_ext`, and `tr_ext(…)`
/// alone read as a call whose result is dropped.
@Test func theFlatViewSaysWhatATailCallMayReturnIfPresent() async throws {
    let path = "Fixtures/Sample/libTailResult.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func body(_ name: String, _ render: (DisassembledFunction) -> String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName == name }, "\(name)")
        return render(function).components(separatedBy: "\n").dropFirst()
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "}" }
    }
    let exit = ControlFlowStructure.tailCallReturn
    #expect(try body("_tr_relay") { $0.renderPseudo() } == ["tr_ext(…)", exit])
    #expect(try body("_tr_relay") { $0.renderStructured() } == ["tr_ext(…)", exit])
    #expect(try body("_tr_pick") { $0.renderPseudo() } == ["tr_ext(…)", exit, "tr_ext(…)", exit])
    // `free` is declared to return nothing, and an exit already recovered
    // is not said twice.
    #expect(try body("_tr_drop") { $0.renderPseudo() } == ["free(arg0)", "tr_ext(…)", exit])
    #expect(try body("_tr_note") { $0.renderPseudo() } == ["tr_ext(…)", "return // x0 = 7"])
}

/// A caller that reads the result proves there is one: the exit is the
/// `return ?` the structured view prints, in a body of one block too.
@Test func theFlatViewReturnsACallerProvenResultAfterATailCallIfPresent() async throws {
    let path = "Fixtures/Sample/libCallerProven.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let tail = try #require(functions.first { $0.displayName == "_tailLeaf" })
    let flat = tail.renderPseudo().components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    let call = try #require(flat.firstIndex(of: "leaf()"), "\(flat)")
    #expect(flat[call + 1] == "return ?", "\(flat)")
    #expect(!flat.contains(ControlFlowStructure.tailCallReturn), "\(flat)")
}

/// A signature that returns `()` says the function returns nothing.
@Test func theFlatViewKeepsATailCallInAFunctionWithASignatureIfPresent() async throws {
    let path = "Fixtures/Sample/libTailResultSwift.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let relay = try #require(functions.first { $0.displayName.hasPrefix("TailResultSwift.relayNothing(") })
    #expect(relay.renderPseudo().contains("tr_void(…)"))
    #expect(!relay.renderPseudo().contains(ControlFlowStructure.tailCallReturn), Comment(rawValue: relay.renderPseudo()))
}

/// Where the exit after a tail call is not a plain return, the flat view
/// adds no `return ?`: an async function's branch out is its suspension,
/// a throwing function's exit may be the throw, and a function that
/// catches a callee's error has not proven which exit carries a value.
@Test func anUnprovenTailCallIsNoPlainReturnInAnAsyncOrThrowingFunctionIfPresent() async throws {
    func flat(_ path: String, _ name: String) async throws -> [String]? {
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            return nil
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path, functionFilter: name) }
        let function = try #require(functions.first { $0.displayName.hasPrefix(name) }, "\(name)")
        return function.renderPseudo().components(separatedBy: "\n").dropFirst().dropLast()
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
    if let awaited = try await flat("Fixtures/Sample/libAsyncCalls.dylib", "AsyncCalls.callBump()") {
        #expect(awaited.last == "let awaited1 = await AsyncCalls.bumpG()", "\(awaited)")
    }
    if let thrower = try await flat("Fixtures/Sample/libF3Errors.Osize.dylib", "F3Errors.tWideFive(") {
        let call = try #require(thrower.firstIndex(of: "OUTLINED_FUNCTION_51(?, ?)"), "\(thrower)")
        #expect(thrower[call + 1] != "return ?", "\(thrower)")
        #expect(thrower.last == "throw ?", "\(thrower)")
    }
    if let catcher = try await flat("Fixtures/Sample/libF3Errors.Osize.dylib", "F3Errors.catchTHugeInt(") {
        // It catches and does not throw: every exit returns its Int.
        #expect(catcher == ["F3Errors.tHugeInt(arg0)", "OUTLINED_FUNCTION_10()", "return ?"], "\(catcher)")
    }
}


/// `identityClassOnly<A: ClassOnly>(A) -> A` at -O is `bl <specialization>;
/// b swift_unknownObjectRetain`: the retain is hidden, so the body printed
/// the specialization call alone and read as returning nothing. Both views
/// render a body of one block the same way.
@Test func aHiddenTailCallInAFunctionThatReturnsAValueSaysSoIfPresent() async throws {
    let path = "Fixtures/Sample/libClassArchetype.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("ClassArchetype.identityClassOnly<") })
    for text in [function.renderPseudo(), function.renderStructured()] {
        let body = text.components(separatedBy: "\n").dropFirst().dropLast().map { $0.trimmingCharacters(in: .whitespaces) }
        #expect(body.count == 2 && body.last == "return ?", "\(body)")
        #expect(body.first?.hasPrefix("function signature specialization") == true, "\(body)")
    }
    // With the runtime shown, the retain has its own line and no second exit.
    let shown = function.renderPseudo(hideRuntime: false)
    #expect(shown.components(separatedBy: "return").count == 2, "\(shown)")
}

/// Only a branch ends the function. `Cow.Storage.values.getter` hides two
/// runtime calls made with `bl` before its `ret`: each is in the middle
/// of the body and is no exit.
@Test func aHiddenCallThatIsNoTailCallIsNoExitIfPresent() async throws {
    let path = "Fixtures/Sample/libCow.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let getter = try #require(functions.first { $0.displayName.hasPrefix("Cow.Storage.values.getter") })
    let body = getter.renderPseudo().components(separatedBy: "\n").dropFirst().dropLast().map { $0.trimmingCharacters(in: .whitespaces) }
    #expect(body == ["return self.values"], "\(body)")
    // A coroutine's resume funclet is `b swift_endAccess`-shaped and has
    // no signature that returns a value: its hidden tail call stays a note.
    let resume = try #require(functions.first { $0.displayName.hasPrefix("Cow.Storage.values.modify") && $0.displayName.hasSuffix("\".resume.0\"") })
    #expect(resume.renderPseudo().contains("1 runtime call hidden") && !resume.renderPseudo().contains("return"), "\(resume.renderPseudo())")
}

/// A function that catches a callee's error and does not throw returns
/// its value on every path. `catchPlainProbe(Int) -> Int` at -Osize ends
/// both arms in `b OUTLINED_FUNCTION_0` (the epilogue): the exit read
/// `return`, as if the function returned nothing.
@Test func aFunctionThatOnlyCatchesAnErrorStillReturnsItsValueIfPresent() async throws {
    let path = "Fixtures/Sample/libPlainErrorABI.Osize.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let catcher = try #require(functions.first { $0.displayName.hasPrefix("PlainErrorABI.catchPlainProbe(") })
    for text in [catcher.renderStructured(), catcher.renderPseudo()] {
        let body = text.components(separatedBy: "\n").dropFirst().dropLast().map { $0.trimmingCharacters(in: .whitespaces) }
        #expect(body.last == "return ?" && !body.contains("return"), "\(body)")
    }
}

/// The same body with no signature: whether the function also throws is
/// not known, and an error exit would carry no value. Callers reading x0
/// prove a value on some exit, not on this one.
@Test func aCatchingFunctionWithNoSignatureClaimsNoValueAtItsExit() {
    let blocks = [
        BasicBlock(startAddress: 0x100, instructions: [
            Instruction(address: 0x100, text: "mov x21, #0x0"),
            Instruction(address: 0x104, text: "cbnz x21, 0x200", controlFlow: .conditionalBranch, branchTarget: 0x200),
        ], successors: [0x108, 0x200]),
        BasicBlock(startAddress: 0x108, instructions: [Instruction(address: 0x108, text: "ret", controlFlow: .return)], successors: []),
        BasicBlock(startAddress: 0x200, instructions: [Instruction(address: 0x200, text: "ret", controlFlow: .return)], successors: []),
    ]
    func exits(signatureKnown: Bool) -> [String] {
        ControlFlowStructure(blocks: blocks, returnsValue: true, signatureKnown: signatureKnown)
            .renderLines(header: "f {", objcLine: nil).map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.hasPrefix("return") }
    }
    #expect(Set(exits(signatureKnown: true)) == ["return ?"], "\(exits(signatureKnown: true))")
    #expect(Set(exits(signatureKnown: false)) == ["return"], "\(exits(signatureKnown: false))")
}
