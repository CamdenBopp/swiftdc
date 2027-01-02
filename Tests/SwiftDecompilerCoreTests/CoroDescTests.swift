import Testing
import Foundation
import MachOKit
import MachOSwiftSection
@testable import SwiftDecompilerCore

/// Sprint 210 (O07-c). A `yielding mutate` accessor of an open class is
/// dispatched through a vtable slot that holds a coro function pointer
/// record: the caller adds the record's first word back to the record
/// and calls that (corodesc.swift). The call rendered
/// `indirect_call(?, recovered_args: […])`.
private func coroDescBodies(_ image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    var bodies: [String: [String]] = [:]
    for function in functions {
        bodies[function.displayName] = function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    return bodies
}

@Test(arguments: ["libCoroDesc.dylib", "libCoroDesc.O.dylib"], [
    ("CoroDesc.bumpNode(CoroDesc.Node) -> ()", "arg0"),
    ("CoroDesc.Node.bumpSelf() -> ()", "self"),
])
func aRecordDispatchNamesItsYieldingAccessorIfPresent(image: String, caller: (name: String, receiver: String)) async throws {
    guard let bodies = try await coroDescBodies(image) else { return }
    let body = try #require(bodies[caller.name], "\(bodies.keys.sorted())")
    let ramp = "CoroDesc.Node.value.yielding_mutate : Swift.Int(self: \(caller.receiver), "
    #expect(body.filter { $0.hasPrefix(ramp) }.count == 1, "\(body)")
    // With the ramp named, the completion is too where its frame and
    // allocator are proven (-O); at -Onone both are reloaded from the
    // frame after a dynamic alloca and the completion stays unresolved.
    let completion = "resume CoroDesc.Node.value.yielding_mutate()"
    if image.hasSuffix(".O.dylib") {
        #expect(body.filter { $0 == completion }.count == 1, "\(body)")
        #expect(!body.contains { $0.contains("indirect_call") }, "\(body)")
    } else {
        #expect(body.filter { $0.contains("indirect_call") }.count == 1, "\(body)")
    }
}

/// An ordinary method's slot holds code and is named as before.
@Test(arguments: ["libCoroDesc.dylib", "libCoroDesc.O.dylib"])
func anOrdinarySlotDispatchIsUnchangedIfPresent(image: String) async throws {
    guard let bodies = try await coroDescBodies(image) else { return }
    #expect(bodies["CoroDesc.pokeNode(CoroDesc.Node) -> ()"]?.contains("virtual CoroDesc.Node.poke(self: arg0)") == true)
    #expect(bodies["CoroDesc.Node.pokeSelf() -> ()"]?.contains("self.poke()") == true)
}

/// The record idiom names nothing on a slot that holds code or an async
/// record, with the word added to another register, with the word
/// called alone, or with the word at +8 (corodescfake.s).
@Test(arguments: ["libCoroDesc.dylib", "libCoroDesc.O.dylib"],
      ["plainSlot", "asyncSlot", "otherBase", "wordAlone", "wordAtEight"])
func aNearMissOfARecordDispatchStaysUnresolvedIfPresent(image: String, method: String) async throws {
    guard let bodies = try await coroDescBodies(image) else { return }
    let body = try #require(bodies["CoroDesc.Node.\(method)() -> ()"], "\(bodies.keys.sorted())")
    #expect(body.filter { $0.contains("indirect_call(?") }.count == 1, "\(body)")
    #expect(!body.contains { $0.contains("yielding") || $0.contains("poke") || $0.contains("later") }, "\(body)")
}

/// A record's relative word is no value: arithmetic on it other than
/// adding it back to its record renders `?`, never an expression.
@Test(arguments: ["libCoroDesc.dylib", "libCoroDesc.O.dylib"])
func aRelativeWordIsNoValueIfPresent(image: String) async throws {
    guard let bodies = try await coroDescBodies(image) else { return }
    let body = try #require(bodies["CoroDesc.Node.wordAsValue() -> ()"], "\(bodies.keys.sorted())")
    #expect(body.contains("CoroDesc.log(?)"), "\(body)")
}

/// An ordinary sign-extending load of a stack slot is untouched: only a
/// vtable slot's value is read as a record.
@Test(arguments: ["libCoroDesc.dylib", "libCoroDesc.O.dylib"])
func anOrdinarySignExtendingLoadKeepsItsValueIfPresent(image: String) async throws {
    guard let bodies = try await coroDescBodies(image) else { return }
    let body = try #require(bodies["CoroDesc.Node.frameWord() -> ()"], "\(bodies.keys.sorted())")
    #expect(body.contains("CoroDesc.log(7)"), "\(body)")
}

/// Node's descriptor marks the yielding accessors' slots as records and
/// no other: `poke()` at 0xa0 is code and `later()` at 0xa8 is an async
/// function's record.
@Test(arguments: ["libCoroDesc.dylib", "libCoroDesc.O.dylib"])
func onlyACalleeAllocatedCoroutineSlotHasARampIfPresent(image: String) throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    let index = VTableIndex.build(in: machO)
    #expect(index.coroutineRampAddress(type: "Node", offset: 0x98) != nil)
    #expect(index.coroutineRampAddress(type: "Node", offset: 0xa0) == nil)
    #expect(index.coroutineRampAddress(type: "Node", offset: 0xa8) == nil)
    #expect(index.methodAddress(type: "Node", offset: 0x98) == nil)
    #expect(index.methodAddress(type: "Node", offset: 0xa0) != nil)
}

@Test func aCoroutineRecordSlotNeedsTheRecordBitAndACoroutineKind() {
    #expect(VTableIndex.holdsCoroutineRecord(isData: true, kind: .modifyCoroutine))
    #expect(VTableIndex.holdsCoroutineRecord(isData: true, kind: .readCoroutine))
    #expect(!VTableIndex.holdsCoroutineRecord(isData: false, kind: .modifyCoroutine))
    #expect(!VTableIndex.holdsCoroutineRecord(isData: false, kind: .readCoroutine))
    for kind in [MethodDescriptorKind.method, .`init`, .getter, .setter] {
        #expect(!VTableIndex.holdsCoroutineRecord(isData: true, kind: kind))
    }
    #expect(!VTableIndex.holdsCoroutineRecord(isData: true, kind: nil))
}
