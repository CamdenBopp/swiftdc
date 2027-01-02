import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A call to an instance member an extension adds is laid out by position,
/// and the list showed every argument register that held a value.
/// `useTagAny(t, s) { t.tag(s) }` parks the opened existential in x4 on its
/// way to x20 and read `Tagger.tag(?, ?, ?, ?, <the projection>)`, a fifth
/// argument for a member whose body reads four. `useKeep(p, x, y) {
/// p.keep(x) &+ y }` read `String.keep(arg1, ?, arg1, arg2)` at -Osize for
/// a member that takes one formal and ignores its `self`.

private func proven(_ callee: String, reads: Int) -> Int? {
    Disassembler.extensionMemberProvenWords(
        callee: callee, provenReads: reads, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex())
}

@Test func anExtensionMemberIsProvenItsFormalsWords() {
    #expect(proven("(extension in M):M.Tagger.tag(Swift.String) -> Swift.Int", reads: 0) == 2)
    #expect(proven("(extension in M):Swift.String.keep(Swift.Int) -> Swift.Int", reads: 0) == 1)
    #expect(proven("(extension in M):M.Tagger.tag3(Swift.Int, Swift.String, Swift.Int) -> Swift.Int", reads: 0) == 4)
    // A Double travels in d0, and a member with no formal has no words.
    #expect(proven("(extension in M):M.Tagger.scale(Swift.Double) -> Swift.Int", reads: 0) == 0)
    #expect(proven("(extension in M):M.Tagger.count() -> Swift.Int", reads: 0) == 0)
}

@Test func theRegistersAnExtensionMembersBodyReadsAreKept() {
    // Self's metadata and witness table follow the String.
    #expect(proven("(extension in M):M.Tagger.tag(Swift.String) -> Swift.Int", reads: 4) == 4)
    #expect(proven("(extension in M):M.Tagger.count() -> Swift.Int", reads: 2) == 2)
    // Fewer than the formals take: the formals stand.
    #expect(proven("(extension in M):M.Tagger.tag(Swift.String) -> Swift.Int", reads: 1) == 2)
}

@Test func anExtensionMemberWithAFormalOfUnknownWordsBoundsNothing() {
    #expect(proven("(extension in M):M.Tagger.put(M.Pair) -> Swift.Int", reads: 1) == nil)
    #expect(proven("(extension in M):M.Tagger.put(Swift.Int, M.Pair) -> Swift.Int", reads: 8) == nil)
}

@Test func onlyAnExtensionsMemberIsBoundThisWay() {
    #expect(proven("M.Grid.put(Swift.Int, Swift.Int) -> ()", reads: 0) == nil)
    #expect(proven("protocol witness for M.Tagger.tag(Swift.String) -> Swift.Int in conformance M.T1 : M.Tagger in M", reads: 0) == nil)
    #expect(proven("merged (extension in M):M.Tagger.tag(Swift.String) -> Swift.Int", reads: 0) == nil)
}

@Test func anExtensionMemberCallShowsNoLeftoverRegisterIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libExtCeiling.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("ExtCeiling.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // x4 only carries the receiver to x20: it is not an argument.
            let any = try body("useTagAny(", flat: flat)
            #expect(!any.contains("__swift_project_boxed_opaque_existential_1(arg0, ?))"), Comment(rawValue: any))
            // The receiver, in x20, is none of the four: it is unknown.
            #expect(
                any.contains(level == "Onone" ? "Tagger.tag(self: ?, …)" : "Tagger.tag(self: ?, ?, ?, ?, ?, …)"),
                Comment(rawValue: any))
            // y, never passed, is still in x3. `keep` ignores its `self`,
            // which nothing then proves: the list says it may be short.
            if level != "O" {
                let keep = try body("useKeep(", flat: flat)
                #expect(
                    keep.contains(level == "Onone" ? "String.keep(arg1, ?, ?, …)" : "String.keep(arg1, …)"),
                    Comment(rawValue: keep))
            }
            // Six registers, all read by `tag3`: nothing is cut or marked.
            let three = try body("useTag3<", flat: flat)
            #expect(three.contains("Tagger.tag3(self: ?, arg2, ?, ?, 7)"), Comment(rawValue: three))
        }
    }
}
