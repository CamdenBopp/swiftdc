import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A static requirement called through a generic parameter's witness
/// table is named `P requirement N (method, static) witness for A`. The
/// `, static` kept the name out of the shape layout, so the call was laid
/// out by position: Self's metadata and table, passed last, were dropped
/// by their spelling and the list closed. `gMake<T: Gauge>(_: T.Type, _ d:
/// Double) { T.make(d) }` read `Gauge requirement 2 (method, static)
/// witness for A()` with d in d0, and `T(scale: d)` read `(init, static)
/// witness for A()`.

@Test func aStaticRequirementsShapeNameIsRecognised() {
    let method = Disassembler.genericShapeWitness("M.P requirement 2 (method, static) witness for A")
    #expect(method?.subject == "A" && method?.kind == "method, static")
    let initializer = Disassembler.genericShapeWitness("M.P requirement 4 (init, static) witness for B1")
    #expect(initializer?.subject == "B1" && initializer?.kind == "init, static")
    let setter = Disassembler.genericShapeWitness("M.P requirement 12 (setter, static) witness for A")
    #expect(setter?.kind == "setter, static")
    // An instance requirement's kind is unchanged.
    #expect(Disassembler.genericShapeWitness("M.P requirement 0 (method) witness for A")?.kind == "method")
}

@Test func onlyTheStaticSuffixIsAcceptedAfterAKind() {
    #expect(Disassembler.genericShapeWitness("M.P requirement 0 (, static) witness for A") == nil)
    #expect(Disassembler.genericShapeWitness("M.P requirement 0 (method, Static) witness for A") == nil)
    #expect(Disassembler.genericShapeWitness("M.P requirement 0 (method,static) witness for A") == nil)
    #expect(Disassembler.genericShapeWitness("M.P requirement 0 (method, static, static) witness for A") == nil)
    #expect(Disassembler.genericShapeWitness("M.P requirement 0 (method, final) witness for A") == nil)
    // An existential's witness is for an argument, static or not.
    #expect(Disassembler.genericShapeWitness("M.P requirement 0 (method, static) witness for arg0") == nil)
}

@Test func aStaticWitnessCallsListIsLeftOpenIfPresent() async throws {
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
        let gauge = "WitnessOpen.Gauge requirement"
        for flat in [false, true] {
            // d is in d0: no general register shows it, and the list
            // does not say the call takes nothing. The metatype in x20
            // is no receiver.
            let make = try body("gMake<", flat: flat)
            #expect(make.contains("\(gauge) 2 (method, static) witness for A(…)"), Comment(rawValue: "\(level): \(make)"))
            // a and b are the registers before Self's metadata.
            let pair = try body("gPair<", flat: flat)
            #expect(
                pair.contains("\(gauge) 3 (method, static) witness for A(arg1, arg2, …)"),
                Comment(rawValue: "\(level): \(pair)"))
            let initializer = try body("gInit<", flat: flat)
            #expect(
                initializer.contains("\(gauge) 4 (init, static) witness for A(…)"),
                Comment(rawValue: "\(level): \(initializer)"))
        }
    }
}
