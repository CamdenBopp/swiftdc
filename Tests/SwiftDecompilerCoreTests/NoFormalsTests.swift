import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A callee whose signature lists no formal was laid out by position, so
/// it took whatever the caller's registers held. noformals.swift's `push`
/// calls `Array<Int>._makeUniqueAndReserveCapacityIfNotUnique()` with its
/// own two parameters still in x0 and x1, and the call read `(self: arg0,
/// arg0, arg1)`.

@Test func aSignatureWithAnEmptyListListsNoFormals() {
    #expect(Disassembler.listsNoFormals("generic specialization <Swift.Int> of Swift.Array._makeUniqueAndReserveCapacityIfNotUnique() -> ()"))
    #expect(Disassembler.listsNoFormals("M.f() -> Swift.Int"))
    #expect(!Disassembler.listsNoFormals("M.f(Swift.Int) -> Swift.Int"))
    #expect(!Disassembler.listsNoFormals("M.f(_: Swift.Int, _: Swift.Int) -> ()"))
    // No signature at all proves nothing.
    #expect(!Disassembler.listsNoFormals("sub_1000"))
}

/// The body is asked as well as the name: any read of an argument
/// register, of the incoming stack, or a transfer that could hand the
/// caller's registers on, and the callee is not shown to take nothing.
@Test func aBodyThatReadsAnyArgumentIsNotArgumentless() {
    func reads(general: Int = 0, floating: Int = 0, may: UInt8 = 0, stack: Bool = false, opaque: Bool = false) -> Bool {
        !Disassembler.readsNoArgument(general: general, floating: floating, mayReadFloating: may,
                                      stack: stack, opaqueTransfer: opaque)
    }
    #expect(!reads())
    #expect(reads(general: 1))
    #expect(reads(floating: 1))
    #expect(reads(may: 0b10))
    #expect(reads(stack: true))
    #expect(reads(opaque: true))
}

@Test func aCalleeWithNoFormalsTakesNoneOfItsCallersRegistersIfPresent() async throws {
    let path = "Fixtures/Sample/libNoFormals.size.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let push = try #require(functions.first { $0.displayName.hasPrefix("NoFormals.push(") })
    let call = try #require(push.instructions.first {
        DisassembledFunction.calleeName(of: $0)?.contains("_makeUniqueAndReserveCapacityIfNotUnique") == true
    })
    #expect(call.callArguments == nil || call.callArguments == [], "\(String(describing: call.callArguments))")
    #expect(call.callSelf == "arg0")
    let line = try #require(push.renderStructured().components(separatedBy: "\n").first {
        $0.contains("_makeUniqueAndReserveCapacityIfNotUnique")
    })
    #expect(line.hasSuffix("_makeUniqueAndReserveCapacityIfNotUnique(self: arg0)"), "\(line)")
}

/// noformalsforward.swift: `Array<Int>._customRemoveLast()` reloads x0 and
/// calls on with x1 up unwritten, so its body cannot show it forwards
/// nothing. Fully specialized, it has no metadata to take, and the site
/// has its receiver: it read `(self: arg0, arg0)`, the caller's parameter.
@Test func aFullySpecializedCalleeWithNoFormalsTakesOnlyItsReceiverIfPresent() async throws {
    let path = "Fixtures/Sample/libNoFormalsForward.size.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    for name in ["popLast", "popText"] {
        let function = try #require(functions.first { $0.displayName.hasPrefix("NoFormalsForward.\(name)(") })
        let call = try #require(function.instructions.first {
            DisassembledFunction.calleeName(of: $0)?.contains("_customRemoveLast") == true
        })
        #expect(call.callArguments == nil || call.callArguments == [], "\(String(describing: call.callArguments))")
        #expect(call.callSelf == "arg0")
        for view in [function.renderStructured(), function.renderPseudo()] {
            let line = try #require(view.components(separatedBy: "\n").first { $0.contains("_customRemoveLast") })
            #expect(line.hasSuffix("_customRemoveLast(self: arg0)"), "\(line)")
        }
    }
    // A merged function takes what its variants differ by: here the
    // specialization it calls. It keeps that argument.
    let push = try #require(functions.first { $0.displayName.hasPrefix("NoFormalsForward.push(") })
    let merged = try #require(push.renderStructured().components(separatedBy: "\n").first {
        $0.contains("_makeUniqueAndReserveCapacityIfNotUnique")
    })
    #expect(merged.contains("merged") && merged.contains("_consumeAndCreateNew"), "\(merged)")
    // And nothing after it: the body writes x1 before reading it, so the
    // caller's own second parameter, still in x1, is no argument. Laid out
    // by position the call ended `…, arg1)`.
    let call = try #require(push.instructions.first {
        DisassembledFunction.calleeName(of: $0)?.contains("_makeUniqueAndReserveCapacityIfNotUnique") == true
    })
    #expect(call.callArguments?.count == 1 && call.callSelf == "arg0", "\(String(describing: call.callArguments))")
    #expect(merged.hasSuffix("-> Swift._ArrayBuffer<A>)"), "\(merged)")
    // `pushText` moves its array into x20 before an unrelated retain, so
    // the receiver is no longer fresh at the merged call and no layout
    // places it. The merged body reads `[x20]` first thing: the call has
    // a receiver, unproven, and says so in both views.
    let pushText = try #require(functions.first { $0.displayName.hasPrefix("NoFormalsForward.pushText(") })
    let textCall = try #require(pushText.instructions.first {
        DisassembledFunction.calleeName(of: $0)?.contains("_makeUniqueAndReserveCapacityIfNotUnique") == true
    })
    #expect(textCall.callSelf == nil && textCall.facts.receiverUnplaced)
    for view in [pushText.renderStructured(), pushText.renderPseudo()] {
        let line = try #require(view.components(separatedBy: "\n").first {
            $0.contains("_makeUniqueAndReserveCapacityIfNotUnique")
        })
        #expect(line.contains("_makeUniqueAndReserveCapacityIfNotUnique(self: ?, generic specialization"), "\(line)")
    }
}

/// A merged function's receiver is unplaced when the functions it merges
/// are instance members and its body is proven to read the x20 it was
/// entered with. Its printed arguments decide nothing: one of them is the
/// constant the merged functions differ in.
@Test func aMergedMembersReceiverIsUnplacedWhereItsBodyReadsIt() throws {
    let disassembler = Disassembler()
    let merged = try #require(disassembler.demangle("_$sSa034_makeUniqueAndReserveCapacityIfNotB0yyFSi_Tg5Tm"))
    #expect(merged.hasPrefix("merged generic specialization <Swift.Int> of Swift.Array."))
    let x20: UInt32 = 1 << 20
    #expect(Disassembler.receiverIsUnplaced(callee: merged, printed: ["constant"], provenEntryReads: x20))
    #expect(Disassembler.receiverIsUnplaced(callee: merged, printed: [], provenEntryReads: x20 | 1))
    // A body not proven to read x20 takes no receiver there.
    #expect(!Disassembler.receiverIsUnplaced(callee: merged, printed: ["constant"], provenEntryReads: 0))
    #expect(!Disassembler.receiverIsUnplaced(callee: merged, printed: ["constant"], provenEntryReads: 1 << 19 | 1 << 21))
    // The same specialization unmerged keeps every parameter of the
    // member, so the member's own rule applies: nothing printed for a
    // method of no formals leaves its receiver unplaced, whatever the
    // body reads.
    let plain = try #require(disassembler.demangle("_$sSa034_makeUniqueAndReserveCapacityIfNotB0yyFSi_Tg5"))
    #expect(Disassembler.receiverIsUnplaced(callee: plain, printed: [], provenEntryReads: x20))
    #expect(Disassembler.receiverIsUnplaced(callee: plain, printed: [], provenEntryReads: 0))
    // A function signature specialization may have dropped a dead `self`.
    let dead = try #require(disassembler.demangle("_$s8DeadSelf4PairV4noneyS2iFTf4nd_n"))
    #expect(dead.hasPrefix("function signature specialization "), "\(dead)")
    #expect(!Disassembler.receiverIsUnplaced(callee: dead, printed: ["arg0"], provenEntryReads: 0))
    // A merged thunk or forwarder binds `self` its own way.
    for symbol in ["_$s4main1CC1fyS2iFTATm", "_$s4main1CC1fyS2iFTjTm"] {
        let wrapped = try #require(disassembler.demangle(symbol))
        #expect(wrapped.hasPrefix("merged "))
        #expect(!Disassembler.receiverIsUnplaced(callee: wrapped, printed: ["1"], provenEntryReads: x20), "\(wrapped)")
    }
    let member = try #require(disassembler.demangle("_$s4main1CC1fyS2iFTm"))
    #expect(Disassembler.receiverIsUnplaced(callee: member, printed: ["1", "9"], provenEntryReads: x20))
    // A merged free function has no receiver whatever its body reads.
    let free = try #require(disassembler.demangle("_$s4main3runyS2iFTm"))
    #expect(free == "merged main.run(Swift.Int) -> Swift.Int")
    #expect(!Disassembler.receiverIsUnplaced(callee: free, printed: ["1"], provenEntryReads: x20))
}

@Test func onlyAFullGenericSpecializationHasNoMetadataToTake() {
    #expect(Disassembler.isFullGenericSpecialization("generic specialization <Swift.Int> of Swift.Array._customRemoveLast() -> Swift.Optional<A>"))
    #expect(!Disassembler.isFullGenericSpecialization("merged generic specialization <Swift.Int> of Swift.Array._makeUniqueAndReserveCapacityIfNotUnique() -> ()"))
    #expect(!Disassembler.isFullGenericSpecialization("generic partial specialization <Swift.Int> of M.f() -> ()"))
    #expect(!Disassembler.isFullGenericSpecialization("function signature specialization <Arg[0] = Dead> of generic specialization <Swift.Int> of M.f() -> ()"))
    #expect(!Disassembler.isFullGenericSpecialization("Swift.Array._customRemoveLast() -> Swift.Optional<A>"))
}

@Test func aCalleeTakesOnlyItsReceiverWhereBothAreProved() {
    let full = "generic specialization <Swift.Int> of Swift.Array._customRemoveLast() -> Swift.Optional<A>"
    #expect(Disassembler.takesOnlyItsReceiver(full, receiverKnown: true))
    // Without the receiver, x0 may be it.
    #expect(!Disassembler.takesOnlyItsReceiver(full, receiverKnown: false))
    // A generic function takes metadata its list omits.
    #expect(!Disassembler.takesOnlyItsReceiver("M.Box.reset() -> ()", receiverKnown: true))
    #expect(!Disassembler.takesOnlyItsReceiver("merged " + full, receiverKnown: true))
}

/// A merged function's call shows no register past both its printed
/// formals and what its body may read. A formal the body ignores is still
/// an argument; another callee is not bounded this way.
@Test func aMergedCalleeIsBoundedByItsFormalsAndItsBody() {
    let none = "merged generic specialization <Swift.Int> of Swift.Array._makeUniqueAndReserveCapacityIfNotUnique() -> ()"
    #expect(Disassembler.mergedCallCeiling(callee: none, mayRead: 1) == 1)
    #expect(Disassembler.mergedCallCeiling(callee: none, mayRead: 0) == 0)
    let two = "merged M.pick(Swift.Int, Swift.Int) -> Swift.Int"
    #expect(Disassembler.mergedCallCeiling(callee: two, mayRead: 3) == 3)
    #expect(Disassembler.mergedCallCeiling(callee: two, mayRead: 1) == 2)
    #expect(Disassembler.mergedCallCeiling(callee: "M.pick(Swift.Int, Swift.Int) -> Swift.Int", mayRead: 1) == nil)
    #expect(Disassembler.mergedCallCeiling(callee: "merged sub_1000", mayRead: 1) == nil)
}

/// A tail call to a merged member is an exit expression, which renders
/// through its own path: `Engine.start()` ends `b <merged start>` with the
/// constant in x0 and printed `return merged ….start(1)`.
@Test func aTailCallToAMergedMemberSaysItsReceiverIsUnplacedIfPresent() async throws {
    let path = "Fixtures/Sample/libFieldVTable.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let start = try #require(functions.first { $0.displayName == "FieldVTable.Engine.start() -> Swift.Int" })
    for view in [start.renderStructured(), start.renderPseudo()] {
        #expect(view.contains("return merged ….start(self: ?, 1)\n"), Comment(rawValue: view))
    }
}
