import Foundation
import Testing
@testable import SwiftDecompilerCore

private func enumStoreBodies(_ level: String) async throws -> [String: String]? {
    let path = "Fixtures/Sample/libEnumStore.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return Dictionary(functions.map { ($0.displayName, $0.renderStructured()) }, uniquingKeysWith: { first, _ in first })
}

/// enumstore.swift at three levels. A constant stored to a field declared
/// a no-payload enum is the case of that tag: `dir = .south` of `Dir: Int
/// { north = 1, east, south, west }` stores 2, and `self.dir = 2` read as
/// raw value 2, `.east`.
@Test(arguments: ["Onone", "O", "Osize"])
func aTagStoredToAnEnumFieldIsItsCaseIfPresent(level: String) async throws {
    guard let bodies = try await enumStoreBodies(level) else { return }
    func body(_ name: String) throws -> String { try #require(bodies[name], "no \(name)") }
    #expect(try body("EnumStore.Ship.turnSouth() -> ()").contains("self.dir = EnumStore.Dir.south"))
    let both = try body("EnumStore.Ship.setBoth() -> ()")
    // The Int beside it keeps its number.
    #expect(both.contains("self.count = 2") && both.contains("self.dir = EnumStore.Dir.west"), Comment(rawValue: both))
    #expect(try body("EnumStore.Ship.raise() -> ()").contains("self.level = EnumStore.Level.high"))
    let choose = try body("EnumStore.Ship.choose(Swift.Bool) -> ()")
    #expect(choose.contains("self.dir = (!arg0 ? EnumStore.Dir.west : EnumStore.Dir.east)"), Comment(rawValue: choose))
    #expect(try body("EnumStore.Boat.turnEast() -> ()").contains("self.dir = EnumStore.Dir.east"))
    // An Optional of the enum is not the enum (nil is 4), and a UInt8 is a number.
    #expect(try body("EnumStore.Ship.setMaybeSouth() -> ()").contains("self.maybe = 2"))
    #expect(try body("EnumStore.Ship.setMaybeNil() -> ()").contains("self.maybe = 4"))
    #expect(try body("EnumStore.Ship.setByteTwo() -> ()").contains("self.byte = 2"))
    // Four enum fields zeroed by one 32-bit store name no one case.
    let quad = try body("EnumStore.Quad.init() -> EnumStore.Quad")
    if level == "Onone" {
        #expect(quad.contains("self.a = EnumStore.Dir.north") && quad.contains("self.d = EnumStore.Dir.north"), Comment(rawValue: quad))
    } else {
        #expect(quad.contains("self.{a, b, c, d} = 0") && !quad.contains("Dir.north"), Comment(rawValue: quad))
    }
}

/// The same through a class argument: `s.dir = .south` stores tag 2, and
/// `arg0.dir = 2` read as raw value 2. An Optional of the enum, a UInt8
/// and an Int stored through the argument keep their numbers.
@Test(arguments: ["Onone", "O", "Osize"])
func aTagStoredToAnArgumentsEnumFieldIsItsCaseIfPresent(level: String) async throws {
    guard let bodies = try await enumStoreBodies(level) else { return }
    func body(_ name: String) throws -> String { try #require(bodies[name], "no \(name)") }
    let set = try body("EnumStore.argShipSet(EnumStore.Ship) -> ()")
    #expect(set.contains("arg0.dir = EnumStore.Dir.south"), Comment(rawValue: set))
    let choose = try body("EnumStore.argShipChoose(EnumStore.Ship, Swift.Bool) -> ()")
    #expect(choose.contains("arg0.dir = (!arg1 ? EnumStore.Dir.west : EnumStore.Dir.east)"), Comment(rawValue: choose))
    let controls = try body("EnumStore.argShipControls(EnumStore.Ship) -> ()")
    #expect(controls.contains("arg0.maybe = 2") && controls.contains("arg0.byte = 2")
            && controls.contains("arg0.count = 2"), Comment(rawValue: controls))
}
