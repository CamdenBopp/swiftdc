import Foundation
import Testing
import MachOKit
@testable import SwiftDecompilerCore

@Test(arguments: ["Fixtures/Sample/libObjCStaticDouble.O0.dylib",
                  "Fixtures/Sample/libObjCStaticDouble.O2.dylib",
                  "Fixtures/Sample/libObjCStaticDouble.Os.dylib"])
func aStaticObjCDoubleAlsoNamesARawPointerReturnIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(!FixturePresenceTests.enforcingFixturePresence, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "dlReturnRawThreeHalf")
    }
    let function = try #require(functions.first { $0.displayName == "_dlReturnRawThreeHalf" })
    for body in [function.renderStructured(), function.renderPseudo()] {
        #expect(body.contains("return // x0 = @(3.5)"), Comment(rawValue: body))
    }
}

@Test(arguments: ["Fixtures/Sample/libObjCStaticDouble.O0.dylib",
                  "Fixtures/Sample/libObjCStaticDouble.O2.dylib",
                  "Fixtures/Sample/libObjCStaticDouble.Os.dylib"])
func aStaticObjCDoubleRequiresItsWholeSealedRuntimeRecordIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(!FixturePresenceTests.enforcingFixturePresence, "missing \(path)")
        return
    }
    let image = URL(fileURLWithPath: path).lastPathComponent
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "dlTake")
    }
    let bodies = Dictionary(uniqueKeysWithValues: functions.map {
        ($0.displayName, [$0.renderStructured(), $0.renderPseudo()])
    })
    for (symbol, literal) in [("_dlTakeThreeHalf", "@(3.5)"),
                              ("_dlTakeNegative", "@(-2.25)"),
                              ("_dlTakeNegativeZero", "@(-0.0)")] {
        for body in try #require(bodies[symbol]) {
            #expect(body.contains("take:\(literal)"), "\(image) \(symbol):\n\(body)")
        }
    }
    for symbol in ["_dlTakeWrongClass", "_dlTakeWrongSection", "_dlTakeInfinity",
                   "_dlTakeFixedValue", "_dlTakeWritable", "_dlTakeInterior"] {
        for body in try #require(bodies[symbol]) {
            #expect(body.contains("take:0x") && !body.contains("take:@("),
                    "unproved Double object in \(image) \(symbol):\n\(body)")
        }
    }
}

@Test func aDoubleClassBindFromAnotherLibraryNamesNoLiteralIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCStaticDoubleOther.Os.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(!FixturePresenceTests.enforcingFixturePresence, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "dlForeignPass")
    }
    let function = try #require(functions.first { $0.displayName == "_dlForeignPass" })
    for body in [function.renderStructured(), function.renderPseudo()] {
        #expect(body.contains("take:0x") && !body.contains("take:@("), Comment(rawValue: body))
    }
}

@Test func aWritableDoubleRecordNamesNoLiteralIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCStaticDoubleWritable.Os.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(!FixturePresenceTests.enforcingFixturePresence, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "dlTakeThreeHalf")
    }
    let function = try #require(functions.first { $0.displayName == "_dlTakeThreeHalf" })
    for body in [function.renderStructured(), function.renderPseudo()] {
        #expect(body.contains("take:0x") && !body.contains("take:@("), Comment(rawValue: body))
    }
}

@Test func aShortDoubleRecordCannotBorrowPayloadFromTheNextSectionIfPresent() throws {
    let path = "Fixtures/Sample/libObjCStaticDoubleShort.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(!FixturePresenceTests.enforcingFixturePresence, "missing \(path)")
        return
    }
    let machO = try MachOFile(url: URL(fileURLWithPath: path))
    let section = try #require(machO.sections64.first { $0.sectionName == "__objc_doubleobj" })
    let resolver = Disassembler.ReferenceResolver(names: [:], stringRanges: [],
                                                   machO: machO, demangleSymbol: { _ in nil })
    #expect(resolver.staticObjCDouble(at: section.layout.addr) == nil)
}
