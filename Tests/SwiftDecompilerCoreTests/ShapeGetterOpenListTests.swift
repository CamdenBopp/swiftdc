import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A getter named by its requirement's index and kind was taken to have
/// no formal. A subscript's getter has the same kind as a property's and
/// takes its indices: `gSub<T: Gauge>(_ t: T, _ d: Double) { t[d] }` read
/// `Gauge requirement 0 (getter) witness for A(self: arg0)` with d in d0,
/// and `cSub(_ c: any Dial, _ d: Double) { c[d] }` read `Dial requirement
/// 0 (getter) witness for arg0(self: ?)`.

@Test func aGetterNamedByShapeDoesNotProveAnEmptyList() throws {
    let getter = try #require(Disassembler.existentialWitnessSubject("M.Named requirement 1 (getter) witness for arg0"))
    #expect(getter.argument == 0 && !getter.takesNoMore)
    let staticGetter = try #require(
        Disassembler.existentialWitnessSubject("M.Named requirement 1 (getter, static) witness for arg3"))
    #expect(staticGetter.argument == 3 && !staticGetter.takesNoMore)
    // A requirement's own name, with an empty parameter list, still does.
    let named = try #require(Disassembler.existentialWitnessSubject("M.Named.name() witness for arg2"))
    #expect(named.argument == 2 && named.takesNoMore)
}

@Test func aShapeNamedGettersListIsLeftOpenIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libWitnessOpen.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("WitnessOpen.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // The subscript's index is in d0.
            let sub = try body("gSub<", flat: flat)
            #expect(
                sub.contains("WitnessOpen.Gauge requirement 0 (getter) witness for A(self: arg0, …)"),
                Comment(rawValue: "\(level): \(sub)"))
            // A property's getter has the same kind, so its list is open
            // as well: nothing in the image tells the two apart.
            let property = try body("gLevel<", flat: flat)
            #expect(
                property.contains("WitnessOpen.Gauge requirement 1 (getter) witness for A(self: arg0, …)"),
                Comment(rawValue: "\(level): \(property)"))
            // A class-bound existential: the object's type and its table
            // are the pair, and the index is in d0.
            let dial = try body("cSub(", flat: flat)
            #expect(
                dial.contains("WitnessOpen.Dial requirement 0 (getter) witness for arg0(…)"),
                Comment(rawValue: "\(level): \(dial)"))
            // An opaque existential's getter, named at -Onone and -O.
            let opaque = try body("eSub(", flat: flat)
            #expect(!opaque.contains("(getter) witness for arg0(self: ?)"), Comment(rawValue: "\(level): \(opaque)"))
            guard level != "Osize" else { continue }
            #expect(
                opaque.contains("WitnessOpen.Gauge requirement 0 (getter) witness for arg0(…)"),
                Comment(rawValue: "\(level): \(opaque)"))
        }
    }
}
