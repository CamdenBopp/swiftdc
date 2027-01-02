import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A member of a type declared inside a function prints with its context
/// after it, so its name has no qualifying dot, no signature layout takes
/// it, and its call is laid out by position. `L(q: a)` in `loc(_ a: Int,
/// _ b: Int)` read `init(q:)(arg0, arg1)`: x1 still held the caller's
/// second parameter, and the initializer takes one.

private let localContext = "L #1 in M.loc(Swift.Int, Swift.Int) -> Swift.Int"

private func proven(_ callee: String, reads: Int) -> Int? {
    Disassembler.localTypeMemberProvenWords(
        callee: callee, provenReads: reads, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex())
}

@Test func aLocalTypesMemberIsProvenItsFormalsWords() {
    #expect(proven("init(q: Swift.Int) -> \(localContext) in \(localContext)", reads: 0) == 1)
    #expect(proven("lm(Swift.Int, Swift.Int) -> Swift.Int in \(localContext)", reads: 0) == 2)
    #expect(proven("name(prefix: Swift.String, _: Swift.Int) -> Swift.Int in \(localContext)", reads: 0) == 3)
    // A Double travels in d0, and a member with no formal has no words.
    #expect(proven("scale(Swift.Double) -> Swift.Int in \(localContext)", reads: 0) == 0)
    #expect(proven("total() -> Swift.Int in \(localContext)", reads: 0) == 0)
}

@Test func theRegistersALocalTypesMembersBodyReadsAreKept() {
    // `self.q` follows the two formals.
    #expect(proven("lm(Swift.Int, Swift.Int) -> Swift.Int in \(localContext)", reads: 3) == 3)
    // Fewer than the formals take: the formals stand.
    #expect(proven("lm(Swift.Int, Swift.Int) -> Swift.Int in \(localContext)", reads: 1) == 2)
}

@Test func aLocalTypesMemberWithAFormalOfUnknownWordsBoundsNothing() {
    #expect(proven("put(M.Pair) -> Swift.Int in \(localContext)", reads: 1) == nil)
    #expect(proven("put(Swift.Int, M.Pair) -> Swift.Int in \(localContext)", reads: 8) == nil)
}

@Test func onlyALocalTypesMemberIsBoundThisWay() {
    // A qualified name is laid out by its signature or as an extension's.
    #expect(proven("M.Grid.put(Swift.Int, Swift.Int) -> ()", reads: 0) == nil)
    #expect(proven("M.Grid.put(Swift.Int) -> Swift.Int in conformance M.Grid : M.P in M", reads: 0) == nil)
    // No context after it: not a local type's member.
    #expect(proven("put(Swift.Int) -> ()", reads: 0) == nil)
    // A closure and a local function are bounded by their bodies.
    #expect(proven("closure #1 (Swift.Int) -> Swift.Int in M.loc(Swift.Int, Swift.Int) -> Swift.Int", reads: 0) == nil)
    #expect(proven("helper #1 (Swift.Int) -> Swift.Int in M.loc(Swift.Int, Swift.Int) -> Swift.Int", reads: 0) == nil)
}

@Test func aLocalTypesInitializerShowsNoLeftoverRegisterIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libLocalMember.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        let function = try #require(functions.first { $0.demangledName?.hasPrefix("LocalMember.loc(") == true })
        for text in [function.renderStructured(), function.renderPseudo()] {
            // x1 is the caller's own second parameter, never set for the call.
            #expect(!text.contains("init(q:)(arg0, arg1)"), Comment(rawValue: text))
            // Only -Onone keeps the initializer's call; the optimizer inlines it.
            if level == "Onone" {
                #expect(text.contains("init(q:)(arg0, …)"), Comment(rawValue: text))
            }
            // Three registers, all read by `lm`: nothing is cut or marked.
            if level != "Osize" {
                #expect(text.contains("return lm(arg1, arg0, arg0)"), Comment(rawValue: text))
            }
        }
    }
}
