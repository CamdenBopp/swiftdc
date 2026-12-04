import Foundation
import Testing
@testable import SwiftDecompilerCore

/// enumargs.swift: a no-payload enum constant in a call is named by its
/// case. The register holds the tag (the declaration index), and printed
/// as a number `use(.south)` read `use(2)`, the raw value of `.east`.
@Test func anEnumConstantArgumentIsNamedByItsCaseIfPresent() async throws {
    for level in ["Onone", "O"] {
        let path = "Fixtures/Sample/libEnumArgs.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String) throws -> String {
            try #require(functions.first { $0.displayName.hasPrefix("EnumArgs.\(name)(") }).renderStructured()
        }
        let south = try body("callSouth")
        #expect(south.contains("EnumArgs.use(EnumArgs.Heading.south)"), "\(level): \(south)")
        let both = try body("callWestThenEast")
        #expect(both.contains("EnumArgs.use(EnumArgs.Heading.west)"), "\(level): \(both)")
        #expect(both.contains("EnumArgs.useBoth(5, EnumArgs.Heading.east)"), "\(level): \(both)")
        // The Int beside it is still a number, and tag 0 is a case too.
        let north = try body("callTwoNorth")
        #expect(north.contains("EnumArgs.useBoth(2, EnumArgs.Heading.north)"), "\(level): \(north)")
    }
}
