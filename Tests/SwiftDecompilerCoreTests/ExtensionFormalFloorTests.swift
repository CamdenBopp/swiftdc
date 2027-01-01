import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A member an extension adds to a value type is laid out by position, and
/// a positional list is trimmed of its unknown tail. With nothing tracked,
/// `a.appending2(b)` read `appending2(self: ?)`: a one-parameter method
/// given no argument, and nothing to say one was lost. A list with fewer
/// words than the printed formals take now ends in `…`.

private func floor(_ callee: String) -> Int? {
    Disassembler.extensionMemberFormalWordFloor(callee, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex())
}

@Test func aStringFormalOfAnExtensionMemberTakesTwoWords() {
    #expect(floor("(extension in M):Swift.String.appending2(Swift.String) -> Swift.String") == 2)
    #expect(floor("(extension in M):Swift.String.maybe(Swift.Optional<Swift.String>) -> Swift.Int") == 2)
}

@Test func anIntegerFormalOfAnExtensionMemberTakesOneWord() {
    #expect(floor("(extension in M):Swift.String.times(Swift.Int) -> Swift.Int") == 1)
    #expect(floor("(extension in M):Swift.String.pick(Swift.Int, Swift.String) -> Swift.String") == 3)
}

@Test func aFormalWithNoProvenGeneralRegisterTakesNone() {
    // A Double travels in d0, and a struct's lowering is not in its name.
    #expect(floor("(extension in M):Swift.String.scaled(Swift.Double) -> Swift.Int") == 0)
    #expect(floor("(extension in M):Swift.String.with(M.Pair) -> Swift.Int") == 0)
    #expect(floor("(extension in M):Swift.String.none() -> Swift.Int") == 0)
}

@Test func onlyAnExtensionsInstanceMemberHasAFloor() {
    #expect(floor("M.W.join(Swift.String) -> Swift.String") == nil)
    #expect(floor("static (extension in M):Swift.String.make(Swift.String) -> Swift.String") == nil)
    #expect(floor("generic specialization <Swift.Int> of (extension in M):Swift.Array.take(Swift.String) -> Swift.Int") == nil)
}

@Test func aPositionalListThatLostAFormalSaysSoIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libExtFormal.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool = false) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("ExtFormal.\(name)(") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        // `o`, two words, is not shown: the list says more follows.
        for flat in [false, true] {
            let appending = try body("useAppending", flat: flat)
            #expect(appending.contains("Swift.String.appending2(self: ?, …)"), Comment(rawValue: appending))
        }
        // One Int formal, shown: nothing is missing and nothing says so.
        let times = try body("useTimes")
        #expect(times.contains("Swift.String.times(self: ?, arg1)"), Comment(rawValue: times))
        #expect(!times.contains("…"), Comment(rawValue: times))
        // At -O the caller reaches a specialization, laid out as found.
        guard level != "O" else { continue }
        let pick = try body("usePick")
        #expect(pick.contains("Swift.String.pick(self: ?, arg1, …)"), Comment(rawValue: pick))
    }
}
