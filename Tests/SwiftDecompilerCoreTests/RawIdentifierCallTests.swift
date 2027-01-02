import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A call to a function named by a raw identifier (SE-0451) was laid out
/// by position: its name is not an ordinary qualified identifier, so no
/// signature layout took it. `f (x) -> y`(r, q) in `callRaw(p, q, r)` read
/// `(arg2, arg1, arg2)`, the caller's x2 as a third argument of a function
/// of two, and `ratio of.parts`(1.5, n) read `(arg0)`, the Double in d0
/// dropped.

private let rawF = "M.`f\u{a0}(x)\u{a0}->\u{a0}y`(Swift.Int, Swift.Int) -> Swift.Int"
private let rawRatio = "M.`ratio\u{a0}of.parts`(Swift.Double, Swift.Int) -> Swift.Double"

private func kinds(_ callee: String, anyContext: Bool = false) -> [Disassembler.ScalarParameterClass]? {
    let layout: Disassembler.SwiftArgumentLayout? = Disassembler.swiftCallArgumentLayout(
        callee: callee, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex(), anyContext: anyContext)
    return layout.flatMap { $0.stack.isEmpty ? $0.slots.map(\.kind) : nil }
}

@Test func aRawIdentifierIsOneComponentOfAName() {
    func member(_ name: String) -> String? {
        Disassembler.memberDot(in: name[...]).map { String(name[name.index(after: $0)...]) }
    }
    #expect(member("M.`f\u{a0}(x)\u{a0}->\u{a0}y`") == "`f\u{a0}(x)\u{a0}->\u{a0}y`")
    // The dots inside it are its own.
    #expect(member("M.`ratio\u{a0}of.parts`") == "`ratio\u{a0}of.parts`")
    #expect(member("M.C.`h(Swift.Int)\u{a0}->\u{a0}Swift.Int`") == "`h(Swift.Int)\u{a0}->\u{a0}Swift.Int`")
    #expect(member("M.C.plain") == "plain")
    // No dot before it: not a qualified name.
    #expect(member("`alone`") == nil)
    #expect(member("Mf`x`") == nil)
    #expect(member("plain") == nil)
}

@Test func aRawNamedFunctionIsLaidOutByItsSignature() {
    #expect(kinds(rawF) == [.integer, .integer])
    #expect(kinds(rawRatio) == [.floating, .integer])
    #expect(kinds("static M.S.`make\u{a0}one`(Swift.Int) -> M.S") == [.integer])
    #expect(kinds("M.plainRatio(Swift.Double, Swift.Int) -> Swift.Double") == [.floating, .integer])
}

@Test func onlyTheMemberMayBeRaw() {
    // A context that is not an ordinary qualified identifier still declines.
    #expect(kinds("function signature specialization <Arg[0] = Dead> of " + rawF, anyContext: true) == nil)
    #expect(kinds("merged " + rawF, anyContext: true) == nil)
    #expect(kinds("M.`a\u{a0}type`.f(Swift.Int) -> Swift.Int", anyContext: true) == nil)
    #expect(kinds("M.`x` infix(Swift.Int, Swift.Int) -> Swift.Int") == nil)
}

@Test func aCallToARawNamedFunctionTakesItsFormalsIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libRawCall.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("RawCall.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // x2 still holds r: it is no third argument.
            let call = try body("callRaw(", flat: flat)
            #expect(call.contains("RawCall.`f\u{a0}(x)\u{a0}->\u{a0}y`(arg2, arg1)"), Comment(rawValue: call))
            #expect(!call.contains("(arg2, arg1, arg2)"), Comment(rawValue: call))
            // The Double is in d0, as it is for the plain-named twin.
            let use = try body("useRaw(", flat: flat)
            #expect(use.contains("RawCall.`ratio\u{a0}of.parts`(1.5, arg0)"), Comment(rawValue: use))
            #expect(use.contains("RawCall.plainRatio(1.5, arg0)"), Comment(rawValue: use))
        }
    }
}
