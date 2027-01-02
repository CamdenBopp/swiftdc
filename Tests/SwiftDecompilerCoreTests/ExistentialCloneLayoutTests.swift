import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A generic specialization of an existential-to-generic clone prints its
/// original's signature and takes the concrete type's registers.
/// `area(_ s: any Shape, _ k: Int, _ j: Int)`'s `<Rect>` clone has the
/// Rect's two words in x0 and x1, k in x2 and j in x3. Seeded from the
/// printed `(ExistClone.Shape, Swift.Int, Swift.Int)`, its `k > 100` read
/// `if (arg2 < 101)` and its `s.w * s.h + k` read `return (arg2 + (arg1 *
/// arg0))`. `late(_ k: Int, _ o: any Obj, _ j: Int, _ m: Int)`'s `<Ob>`
/// clone passes m in x3 and read `mark(arg2)`.

private let existential = "function signature specialization <Arg[0] = Existential To Protocol Constrained Generic> of "
private let area = "ExistClone.area(ExistClone.Shape, Swift.Int, Swift.Int) -> Swift.Int"
private let late = "ExistClone.late(Swift.Int, ExistClone.Obj, Swift.Int, Swift.Int) -> Swift.Int"

private func keeps(_ name: String) -> Bool { Disassembler.signatureSpecializationKeepsLayout(name) }

/// Whether a render names a formal (`arg0`, `arg1.w`); `recovered_args` is none.
private func namesAFormal(_ text: String) -> Bool { text.contains(#/arg\d/#) }

private func seeds(symbol: String, name: String) -> (scalars: [String: Int], tables: [String: Int])? {
    let function = DisassembledFunction(
        symbol: symbol, demangledName: name, startAddress: 0x1000, instructions: [], source: .symbol)
    return Disassembler.swiftArgumentRegisters(
        of: function, isOpaqueExistential: { $0 == "ExistClone.Shape" },
        isClassBoundExistential: { $0 == "ExistClone.Obj" }, keepingProvenPrefix: true
    ).map { (scalars: $0.scalars, tables: $0.existentialTables) }
}

@Test func aGenericSpecializationNamesWhatItSpecializes() {
    #expect(Disassembler.genericSpecializationTarget("generic specialization <M.Rect> of " + existential + area)
        == existential + area)
    #expect(Disassembler.genericSpecializationTarget(
        "generic specialization <Swift.Array<Swift.Int>> of M.f<A>(A, Swift.Int) -> Swift.Int")
        == "M.f<A>(A, Swift.Int) -> Swift.Int")
    #expect(Disassembler.genericSpecializationTarget(
        "generic not re-abstracted specialization <Swift.Int> of M.f<A>(A) -> A") == "M.f<A>(A) -> A")
    // Not a generic clause: the signature specialization is read by its own rule.
    #expect(Disassembler.genericSpecializationTarget(
        "function signature specialization <Arg[0] = Dead> of M.f(Swift.Int, Swift.Int) -> Swift.Int") == nil)
    #expect(Disassembler.genericSpecializationTarget(
        "merged generic specialization <Swift.Int> of M.f<A>(A) -> A") == nil)
    #expect(Disassembler.genericSpecializationTarget(area) == nil)
}

@Test func aGenericSpecializationKeepsItsLayoutOnlyIfWhatItSpecializesDoes() {
    #expect(!keeps("generic specialization <ExistClone.Rect> of " + existential + area))
    #expect(!keeps("generic specialization <ExistClone.Ob> of function signature specialization <Arg[1] = Existential To Protocol Constrained Generic> of " + late))
    #expect(!keeps("generic specialization <Swift.Int> of function signature specialization <Arg[0] = Dead> of M.f<A>(Swift.Int, A) -> Swift.Int"))
    #expect(!keeps("function signature specialization <Arg[1] = Owned To Guaranteed> of generic specialization <ExistClone.Rect> of " + existential + area))
    // What it specializes keeps its registers, so the printed list stands.
    #expect(keeps("generic specialization <Swift.Int> of M.f<A>(A, Swift.Int) -> Swift.Int"))
    #expect(keeps("generic specialization <M.Node> of function signature specialization <Arg[0] = Owned To Guaranteed> of M.f<A>(A, Swift.Int) -> Swift.Int"))
    #expect(keeps("function signature specialization <Arg[0] = Owned To Guaranteed> of generic specialization <M.Node> of M.f<A>(A, Swift.Int) -> Swift.Int"))
}

@Test func anExistentialClonesSpecializationSeedsNoFormal() throws {
    // The original is seeded as its name prints it: the closures work.
    let original = try #require(seeds(symbol: "_$s10ExistClone4areaySiAA5Shape_p_S2itF", name: area))
    #expect(original.scalars == ["x0": 0, "x1": 1, "x2": 2])
    let originalLate = try #require(seeds(symbol: "_$s10ExistClone4lateyS2i_AA3Obj_pS2itF", name: late))
    #expect(originalLate.scalars == ["x0": 0, "x1": 1, "x3": 2, "x4": 3])
    #expect(originalLate.tables == ["x2": 1])
    // The clones print the same lists and take other registers.
    #expect(seeds(
        symbol: "_$s10ExistClone4areaySiAA5Shape_p_S2itFTf4enn_nAA4RectV_Tg5",
        name: "generic specialization <ExistClone.Rect> of " + existential + area) == nil)
    #expect(seeds(
        symbol: "_$s10ExistClone4lateyS2i_AA3Obj_pS2itFTf4nenn_nAA2ObC_Tg5",
        name: "generic specialization <ExistClone.Ob> of function signature specialization <Arg[1] = Existential To Protocol Constrained Generic> of " + late) == nil)
}

@Test func anExistentialClonesSpecializationNamesNoFormalIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libExistClone.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ prefix: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix(prefix) == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        guard level != "Onone" else {
            // The existential specializer does not run: no clone, and the
            // original is its own signature.
            #expect(!functions.contains { $0.demangledName?.contains("Existential To Protocol Constrained Generic") == true })
            let original = try body("ExistClone.area(", flat: false)
            #expect(original.contains("if (arg1 <= 100)"), Comment(rawValue: original))
            #expect(original.contains("ExistClone.sink(arg2)"), Comment(rawValue: original))
            continue
        }
        for flat in [false, true] {
            // x2 is k and x3 is j: neither is the `arg2` the printed list
            // puts in x2, and x0 and x1 are the two words of `s`.
            let rect = try body("generic specialization <ExistClone.Rect> of function signature specialization", flat: flat)
            #expect(!namesAFormal(rect), Comment(rawValue: rect))
            #expect(rect.contains("ExistClone.sink(?)"), Comment(rawValue: rect))
            if !flat { #expect(rect.contains("if (x2 < 0x65)"), Comment(rawValue: rect)) }
            // x3 is m, not j, and x2 is j, not a witness table.
            let ob = try body("generic specialization <ExistClone.Ob> of function signature specialization", flat: flat)
            #expect(!namesAFormal(ob), Comment(rawValue: ob))
            #expect(ob.contains("ExistClone.mark(?)"), Comment(rawValue: ob))
            #expect(ob.contains("ExistClone.mark2(?)"), Comment(rawValue: ob))
            // The generic clone it was made from is unseeded as before.
            let generic = try body("function signature specialization <Arg[0] = Existential To Protocol Constrained Generic> of ExistClone.area(", flat: flat)
            #expect(!namesAFormal(generic), Comment(rawValue: generic))
            if !flat { #expect(generic.contains("if (x1 < 0x65)"), Comment(rawValue: generic)) }
            // A generic specialization of an ordinary generic function
            // follows the signature its symbol proves: its seeds stand.
            let twice = try body("generic specialization <ExistClone.Rect> of ExistClone.twice<", flat: flat)
            #expect(twice.contains("return ((arg0.h * arg0.w) + (arg1 << 1))"), Comment(rawValue: twice))
        }
    }
}
