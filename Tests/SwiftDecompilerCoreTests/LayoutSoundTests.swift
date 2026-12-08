import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Call argument layouts that must come from the callee's ABI, never from the
/// registers the caller happened to leave (`layoutsound.swift`, -O).
private func layoutSoundStructured(_ prefix: String) async throws -> String? {
    let path = "Fixtures/Sample/libLayoutSound.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return try #require(functions.first { $0.displayName.hasPrefix(prefix) }, "no \(prefix)").renderStructured()
}

/// `_Concurrency` is built with module ABI name `Swift`, so its frozen
/// `Task` demangles as `Swift.Task` while the frozen table spells it
/// `_Concurrency.Task`. Missed there, `Task` read as resilient and the
/// caller's x20 became the `self` of a static member.
@Test func aConcurrencyFrozenTypeIsFrozenUnderItsSwiftNameIfPresent() async throws {
    #expect(Disassembler.sdkFrozenMutatingMembers("Swift.Task") != nil)
    #expect(Disassembler.sdkFrozenMutatingMembers("Swift.TaskPriority") == nil)
    guard let check = try await layoutSoundStructured("LayoutSound.checkThenAdd(") else { return }
    #expect(!check.contains("checkCancellation(self:"), Comment(rawValue: check))
    let priority = try #require(try await layoutSoundStructured("LayoutSound.priorityRaw("))
    #expect(!priority.contains("currentPriority.getter(self:"), Comment(rawValue: priority))
}

/// An imported struct its library does not declare `@frozen` is resilient:
/// its instance getter takes `self` by address in x20 and nothing in x0.
/// Laid out by position, `d.timeIntervalSince1970` after `let k = token()`
/// read `Date.timeIntervalSince1970.getter(r0)`, and `TaskPriority.rawValue`
/// took the previous call's result as its argument.
@Test func aResilientSystemGetterTakesOnlySelfIfPresent() async throws {
    #expect(Disassembler.resilientSystemGetterReceiver(
        "Foundation.Date.timeIntervalSince1970.getter : Swift.Double") == "Foundation.Date")
    #expect(Disassembler.resilientSystemGetterReceiver("Swift.String.count.getter : Swift.Int") == nil)
    // A generic one passes its metadata too; `TaskGroup` is frozen.
    #expect(Disassembler.resilientSystemGetterReceiver("Swift.AsyncStream.count.getter : Swift.Int") == nil)
    #expect(Disassembler.resilientSystemGetterReceiver("Swift.TaskGroup.isEmpty.getter : Swift.Bool") == nil)
    guard let stamped = try await layoutSoundStructured("LayoutSound.stampedSeconds(") else { return }
    #expect(stamped.contains("Foundation.Date.timeIntervalSince1970.getter(self: ?)"), Comment(rawValue: stamped))
    let priority = try #require(try await layoutSoundStructured("LayoutSound.priorityRaw("))
    #expect(priority.contains("Swift.TaskPriority.rawValue.getter(self: ?)"), Comment(rawValue: priority))
}

/// A constrained extension's clause (`Swift.Task< where A == Swift.Never, B
/// == Swift.Never>`) is no part of how its members are called. It failed
/// the identifier test, so `Task.checkCancellation()` read `(arg0, arg1)`,
/// `Task.isCancelled.getter` read `(arg0)`, and the String separator of
/// `joined(separator:)` read as two arguments.
@Test func aConstrainedExtensionMemberTakesItsDeclaredFormalsIfPresent() async throws {
    #expect(Disassembler.swiftCallArgumentLayout(
        callee: "static Swift.Array< where A == Swift.String>.make(Swift.Int) -> ()",
        enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex())?.slots.count == 1)
    guard let check = try await layoutSoundStructured("LayoutSound.checkThenAdd(") else { return }
    #expect(check.contains("B == Swift.Never>.checkCancellation()"), Comment(rawValue: check))
    let cancelled = try #require(try await layoutSoundStructured("LayoutSound.cancelledOr("))
    #expect(cancelled.contains("B == Swift.Never>.isCancelled.getter()"), Comment(rawValue: cancelled))
    let join = try #require(try await layoutSoundStructured("LayoutSound.joinWith("))
    #expect(join.contains("joined(separator:)(self: local_38, ?)"), Comment(rawValue: join))
}

/// The register an indirect call goes through is its target. After a
/// resilient `super.value()`'s `bl method lookup function; blr x0`, the
/// lookup's result read as the call's first argument. The lookup of
/// Base's own descriptor on Base's metadata names the call (sprint #136).
@Test func anIndirectCallsTargetRegisterIsNoArgumentIfPresent() async throws {
    #expect(Disassembler.indirectBranchRegister("blr\tx0") == 0)
    #expect(Disassembler.indirectBranchRegister("braa x3, x17") == 3)
    #expect(Disassembler.indirectBranchRegister("bl 0x1000") == nil)
    guard let value = try await layoutSoundStructured("LayoutSound.Derived.value(") else { return }
    #expect(value.contains("return (LayoutSoundBase.Base.value(self: self) + 7)"), Comment(rawValue: value))
    #expect(!value.contains("recovered_args: [method lookup"), Comment(rawValue: value))
}

/// A call to an unknown target does not show an argument register still
/// holding its own entry value as passed: `f(a, b)` through a C function
/// pointer leaves b in x2 too, and read `recovered_args: [arg1, arg2,
/// arg2, …]` (`layoutsound_c.c`, -O2).
@Test func anUnknownCalleeDoesNotTakeUntouchedEntryRegistersIfPresent() async throws {
    let path = "Fixtures/Sample/libLayoutSoundC.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let apply = try #require(functions.first { $0.displayName == "_layout_apply" }).renderStructured()
    #expect(apply.contains("indirect_call(?, recovered_args: [arg1, arg2, …])"), Comment(rawValue: apply))
}

/// A required initializer or a class method reached through self's vtable
/// takes the metatype in x20: `type(of: self).init(sides:)` read
/// `self.__allocating_init(sides:)(…)`.
@Test func aMetatypeSelfDispatchNamesTypeOfSelfIfPresent() async throws {
    #expect(DisassembledFunction.selfDispatchCall("static M.C.kind() -> Swift.Int", typeOfSelf: true) == "type(of: self).kind")
    // From a class method, self already is the metatype.
    #expect(DisassembledFunction.selfDispatchCall("static M.C.kind() -> Swift.Int", typeOfSelf: false) == "self.kind")
    #expect(DisassembledFunction.selfDispatchCall("M.C.area(Swift.Int) -> Swift.Int", typeOfSelf: false) == "self.area")
    guard let clone = try await layoutSoundStructured("LayoutSound.Shape.clone(") else { return }
    #expect(clone.contains("return type(of: self).__allocating_init(sides:)((self.sides + 1))"),
            Comment(rawValue: clone))
}
