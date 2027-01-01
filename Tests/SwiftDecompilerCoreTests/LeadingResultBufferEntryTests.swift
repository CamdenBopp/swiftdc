import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A tuple result with an address-only element is returned through
/// buffers passed ahead of the formals, from x0, and the entry was seeded
/// as if the formals started there. `anyInt(_ k: Int, _ j: Int) -> (Any,
/// Int)` read `sink(arg1)` and `mem64[arg0] = arg1` for sink(k) and the
/// store of k through the buffer, `Duo.anyInt` named self.a `self.b`, and
/// `Hold<T>.both` called its second buffer `type metadata for Self`.
/// leadingbuffers.swift states each body's behaviour.

private func buffers(_ name: String) -> Bool {
    Disassembler.mayTakeUncountedResultBuffers(
        name, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex(), fieldMaps: [:])
}

@Test func aTupleResultWithAnElementNotProvenLoadableMayTakeBuffers() {
    #expect(buffers("M.anyInt(Swift.Int, Swift.Int) -> (Any, Swift.Int)"))
    // A member of a generic type prints no generic clause of its own.
    #expect(buffers("M.Keep.pair(Swift.Int, Swift.Int) -> (A, Swift.Int)"))
    #expect(buffers("M.Hold.both(Swift.Int) -> (A, A)"))
    // Labels are not part of an element's type.
    #expect(buffers("Swift.Set.insert(__owned A) -> (inserted: Swift.Bool, memberAfterInsert: A)"))
    // A struct this image does not lay out may be address-only.
    #expect(buffers("M.ptInt(Swift.Int, Swift.Int) -> (Other.Pt, Swift.Int)"))
    // A getter's type is its result.
    #expect(buffers("M.Duo.anyPair.getter : (Any, Swift.Int)"))
}

@Test func aTupleOfLoadableElementsTakesNoBuffer() {
    #expect(!buffers("M.plain(Swift.Int, Swift.Int) -> (Swift.Int, Swift.Int)"))
    #expect(!buffers("M.named() -> (text: Swift.String, count: Swift.Optional<Swift.Int>)"))
    // An Array of a type parameter is still one pointer.
    #expect(!buffers("M.Keep.all() -> (Swift.Array<A>, Swift.Int)"))
    // `_HashTable.Bucket` is one frozen word.
    #expect(!buffers("Swift.__RawDictionaryStorage.find<A where A: Swift.Hashable>(A) -> (bucket: Swift._HashTable.Bucket, found: Swift.Bool)"))
}

@Test func aTupleInATupleIsJudgedByItsOwnElements() {
    #expect(!buffers("M.nest() -> (Swift.Int, (Swift.Int, Swift.Int))"))
    #expect(buffers("M.nest() -> (Swift.Int, (Swift.Int, Any))"))
    // Past the depth bound nothing is proven.
    let deep = (0 ..< 12).reduce("Swift.Int") { inner, _ in "(Swift.Int, \(inner))" }
    #expect(buffers("M.deep() -> \(deep)"))
}

@Test func aResultThatIsNoTupleTakesNoLeadingBuffer() {
    // One address-only result is returned through x8.
    #expect(!buffers("M.one(Swift.Int) -> Any"))
    #expect(!buffers("M.none(Swift.Int) -> ()"))
    #expect(!buffers("M.Duo.a.getter : Swift.Int"))
    // A tuple formal is not a tuple result.
    #expect(Disassembler.mayPrintTupleResult("M.take(pair: (Swift.Int, Any)) -> Swift.Int"))
    #expect(!buffers("M.take(pair: (Swift.Int, Any)) -> Swift.Int"))
}

@Test func aGenericFunctionsOwnTupleIsLeftToItsOwnCount() {
    let split = "M.split<A>(A, Swift.Int) -> (A, Swift.Int)"
    #expect(Disassembler.leadingTupleResultBuffers(split) == 1)
    #expect(!buffers(split))
}

@Test func theTextCheckNeedsATupleAfterAnArrowOrAColon() {
    #expect(Disassembler.mayPrintTupleResult("M.anyInt(Swift.Int) -> (Any, Swift.Int)"))
    #expect(Disassembler.mayPrintTupleResult("M.Duo.anyPair.getter : (Any, Swift.Int)"))
    #expect(!Disassembler.mayPrintTupleResult("M.none(Swift.Int) -> ()"))
    #expect(!Disassembler.mayPrintTupleResult("M.plain(Swift.Int, Swift.Int) -> Swift.Int"))
    #expect(!Disassembler.mayPrintTupleResult("M.Duo.a.getter : Swift.Int"))
}

@Test func anEntryThatMayTakeResultBuffersSeedsNoGeneralRegisterIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libLeadingBuffers.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ prefix: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix(prefix) == true }, "\(prefix)")
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // x0 is the Any's buffer, k is x1 and j is x2: nothing is arg0.
            let anyInt = try body("LeadingBuffers.anyInt(", flat: flat)
            #expect(!anyInt.contains("arg"), Comment(rawValue: anyInt))
            #expect(anyInt.contains("LeadingBuffers.sink(?)"), Comment(rawValue: anyInt))
            // A value self in registers follows the formals that follow
            // the buffer: x3 is self.a, not self.b.
            let duo = try body("LeadingBuffers.Duo.anyInt(", flat: flat)
            #expect(!duo.contains("arg") && !duo.contains("self.") && !duo.contains("entry_self"),
                    Comment(rawValue: duo))
            // A getter's self starts in x1.
            let getter = try body("LeadingBuffers.Duo.anyPair.getter", flat: flat)
            #expect(!getter.contains("self.") && !getter.contains("entry_self"), Comment(rawValue: getter))
            // A class's self is in x20 whatever comes first in x0.
            let keep = try body("LeadingBuffers.Keep.pair(", flat: flat)
            #expect(!keep.contains("arg"), Comment(rawValue: keep))
            #expect(keep.contains("(self + ?)"), Comment(rawValue: keep))
            // Two buffers, then k, then the metadata: x1 is no metadata.
            let both = try body("LeadingBuffers.Hold.both(", flat: flat)
            #expect(!both.contains("arg0") && !both.contains("type metadata for Self"), Comment(rawValue: both))
            #expect(both.contains(", self, …]"), Comment(rawValue: both))
            // The witness stores through its two buffers; k is x2.
            let witness = try body("protocol witness for LeadingBuffers.Twin.twin(", flat: flat)
            #expect(!witness.contains("arg0"), Comment(rawValue: witness))
            // The specialization kept the String's buffer in x0.
            if level != "Onone" {
                let specialized = try body("generic specialization <Swift.String> of LeadingBuffers.Keep.pair(", flat: flat)
                #expect(!specialized.contains("arg"), Comment(rawValue: specialized))
            }
            // Loadable elements take no buffer, and k is still arg0: two
            // Ints, a struct this image lays out, two class references.
            for name in ["plain(", "ptInt(", "Node.twin("] {
                let direct = try body("LeadingBuffers.\(name)", flat: flat)
                #expect(direct.contains("LeadingBuffers.sink(arg0)"), Comment(rawValue: direct))
            }
        }
    }
}
