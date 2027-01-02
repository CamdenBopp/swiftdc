import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A generic function's requirement list was searched for type parameters
/// by spelling, and the root of every qualified word in it was taken for
/// one. In a module named `M7`, `wDD<A, B where A: M7.Q, B: M7.R>(M7.DD, A,
/// B)` made `M7` a parameter, and `M7.DD` (two Doubles, d0 and d1) a value
/// of one, passed as an address in x0. T's metadata, in x2, was seeded in
/// x3 and every table after it a register late, so `u.r2()`, through U's R
/// table in x5, read `M7.Q requirement 2 (method) witness for A(self:
/// arg2, …)`, and `t.q1()` was an unresolved call.

private func named(_ requirements: String) -> Set<String> {
    Disassembler.typeParametersNamed(inRequirements: Substring(requirements))
}

private func layout(_ callee: String) -> Disassembler.SwiftArgumentLayout? {
    Disassembler.swiftCallArgumentLayout(
        callee: callee, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex(), anyContext: false)
}

@Test func aQualifiedConstraintNamesNoTypeParameter() {
    #expect(named("A: M7.Q, B: M7.R") == ["A", "B"])
    #expect(named("A: P6.Box<P6.K, Swift.Int>") == ["A"])
    #expect(named("A == C2.Thing") == ["A"])
    #expect(named("A.Element == B.Element") == ["A"])
}

@Test func aRequirementsSubjectNamesItsTypeParameter() {
    #expect(named("A1: Swift.CodingKey") == ["A1"])
    // The subject is qualified when it is a member type of the parameter.
    #expect(named("A1.Element: Swift.Equatable") == ["A1"])
}

@Test func anUnqualifiedWordPastTheSubjectNamesATypeParameter() {
    #expect(named("A: Swift.Sequence, A.Element == B1") == ["A", "B1"])
    #expect(named("A: M.Box<M.K, B1>") == ["A", "B1"])
}

@Test func aFormalOfAModuleSpelledAsAParameterIsNoGenericValue() {
    // With no field map `M7.DD` has no known registers: it and the formals
    // after it are unplaced. As a value of a parameter it was one pointer,
    // and all three were placed.
    let aggregate = layout("M7.wDD<A, B where A: M7.Q, B: M7.R>(M7.DD, A, B) -> Swift.Int")
    #expect(aggregate?.slots.isEmpty == true && aggregate?.unplaced == 3)
    // The parameters themselves are still addresses.
    let scalar = layout("M7.wInt<A, B where A: M7.Q, B: M7.R>(Swift.Int, A, B) -> Swift.Int")
    #expect(scalar?.slots.count == 3 && scalar?.unplaced == 0)
    // A member's own parameter, named only as a requirement's subject.
    let member = layout("M.f<A where A1: Swift.Equatable>(A1.Type, Swift.Int) -> Swift.Int")
    #expect(member?.slots.count == 2 && member?.unplaced == 0)
}

@Test func aModuleSpelledAsAParameterKeepsItsWitnessCallsIfPresent() async throws {
    let q1 = "M7.Q requirement 1 (method) witness for A(self: arg1, …)"
    let r2 = "M7.R requirement 2 (method) witness for B(self: arg2, …)"
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libM7.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("M7.\(name)<") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            for name in ["wInt", "wDI", "wDD", "wEmpty", "wBI", "wThree", "wCBX"] {
                let text = try body(name, flat: flat)
                // No body calls q0, q2, r0 or r1.
                for absent in ["M7.Q requirement 0", "M7.Q requirement 2", "M7.R requirement 0", "M7.R requirement 1"] {
                    #expect(!text.contains(absent), Comment(rawValue: text))
                }
            }
            // T's metadata is in x2 after two Doubles or nothing, in x4
            // after a Bool and an Int, in x5 after three Ints. -Osize
            // outlines the calls of all but wThree.
            let resolved = level == "Osize" ? ["wThree"] : ["wInt", "wDI", "wDD", "wEmpty", "wBI", "wThree"]
            for name in resolved {
                let text = try body(name, flat: flat)
                #expect(text.contains(q1), Comment(rawValue: text))
                #expect(text.contains(r2), Comment(rawValue: text))
            }
            // A class-bound existential's two words are not laid out: no
            // metadata or table is seeded, and neither call is named.
            let existential = try body("wCBX", flat: flat)
            #expect(!existential.contains("witness for"), Comment(rawValue: existential))
        }
    }
}
