import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A requirement called on an opaque existential argument passes the
/// container's metadata and witness table after the formals. Laid out by
/// position, the two loads were dropped as unknown and the list closed.
/// `eScaled(_ e: any Gauge, _ d: Double) { e.scaled(d) }` read `Gauge
/// requirement 5 (method) witness for arg0(self: ?)` with d in d0, and
/// `eLabel(e, s) { e.label(s) }` read the same with the String in x0 and
/// x1.

private let metadata = AbstractValue.loadedFrom(.argument(0), offset: 0x18)
private let table = AbstractValue.loadedFrom(.argument(0), offset: 0x20)

private func pair(_ values: [AbstractValue], argument: Int = 0) -> Int? {
    Disassembler.opaqueExistentialWitnessPair(in: values, argument: argument)
}

@Test func anOpaqueExistentialsMetadataAndTableEndTheFormals() {
    #expect(pair([metadata, table]) == 0)
    #expect(pair([.argument(1), .argument(2), metadata, table]) == 2)
    // A String's two words, neither followed.
    #expect(pair([.unknown, .unknown, metadata, table]) == 2)
    // The second protocol's table of `any P & Q`.
    #expect(pair([metadata, .loadedFrom(.argument(0), offset: 0x28)]) == 0)
    // A register the caller left after the pair.
    #expect(pair([.argument(1), metadata, table, .argument(3)]) == 1)
    // The last pair: what a witness takes after its formals.
    #expect(pair([metadata, table, metadata, table]) == 2)
}

@Test func anythingButThatPairIsNoWitnessPair() {
    #expect(pair([]) == nil)
    #expect(pair([metadata]) == nil)
    #expect(pair([table, metadata]) == nil)
    #expect(pair([metadata, .argument(1), table]) == nil)
    // Another argument's container, in either word.
    #expect(pair([metadata, table], argument: 1) == nil)
    #expect(pair([metadata, .loadedFrom(.argument(1), offset: 0x20)]) == nil)
    // A word of the value buffer, and an unaligned one.
    #expect(pair([metadata, .loadedFrom(.argument(0), offset: 0x10)]) == nil)
    #expect(pair([metadata, .loadedFrom(.argument(0), offset: 0x24)]) == nil)
    // A class-bound existential's table is another value.
    #expect(pair([metadata, .existentialWitnessTable(argument: 0)]) == nil)
}

@Test func anOpaqueExistentialWitnessCallsListIsLeftOpenIfPresent() async throws {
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
            let scaled = try body("eScaled(", flat: flat)
            let label = try body("eLabel(", flat: flat)
            let sum = try body("eSum(", flat: flat)
            // No level says a call through the table takes only `self`.
            for text in [scaled, label, sum] {
                #expect(!text.contains("witness for arg0(self: ?)"), Comment(rawValue: "\(level): \(text)"))
                #expect(!text.contains("witness for arg0(self: ?, arg1, arg2)"), Comment(rawValue: "\(level): \(text)"))
            }
            // At -Osize the table's word is loaded in an outlined
            // fragment and the call is not named.
            guard level != "Osize" else { continue }
            // d is in d0, and the pair is in x0 and x1.
            #expect(scaled.contains("\(gauge) 5 (method) witness for arg0(…)"), Comment(rawValue: "\(level): \(scaled)"))
            // The String is the two registers before the pair.
            let labelCall = try #require(
                label.components(separatedBy: "\n").first { $0.contains("\(gauge) 6 (method) witness for arg0(") },
                Comment(rawValue: "\(level): \(label)"))
            #expect(labelCall.hasSuffix("…)"), Comment(rawValue: "\(level): \(labelCall)"))
            #expect(!labelCall.contains("[arg0 + "), Comment(rawValue: "\(level): \(labelCall)"))
            // Neither word of the String is a value the tracer holds, and
            // the pair in x2 and x3 says the formals take two registers.
            #expect(
                labelCall.contains("\(gauge) 6 (method) witness for arg0(?, ?, …)"),
                Comment(rawValue: "\(level): \(labelCall)"))
            // a and b, then the pair.
            #expect(
                sum.contains("\(gauge) 7 (method) witness for arg0(arg1, arg2, …)"),
                Comment(rawValue: "\(level): \(sum)"))
        }
    }
}
