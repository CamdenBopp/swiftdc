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

/// An enum field compared with a tag names the case: `ldrb w8, [x20,
/// #0x10]; cmp w8, #2` of `dir == .south` read `(self.dir & 255) == 2`,
/// raw value 2. The same through a class argument and a by-value self.
/// An Optional of the enum and a UInt8 keep their numbers.
@Test(arguments: ["Onone", "O", "Osize"])
func anEnumFieldComparedWithATagNamesTheCaseIfPresent(level: String) async throws {
    guard let bodies = try await enumStoreBodies(level) else { return }
    func body(_ name: String) throws -> String { try #require(bodies[name], "no \(name)") }
    func expectContains(_ name: String, _ text: String) throws {
        let rendered = try body(name)
        #expect(rendered.contains(text), Comment(rawValue: rendered))
    }
    try expectContains("EnumStore.Ship.isSouth() -> Swift.Bool", "self.dir == EnumStore.Dir.south")
    try expectContains("EnumStore.Ship.pickBy() -> Swift.Int", "(self.dir != EnumStore.Dir.west) ?")
    try expectContains("EnumStore.Boat.isEast() -> Swift.Bool", "self.dir == EnumStore.Dir.east")
    try expectContains("EnumStore.argShipIs(EnumStore.Ship) -> Swift.Bool", "arg0.dir == EnumStore.Dir.south")
    try expectContains("EnumStore.argBoatIs(EnumStore.Boat) -> Swift.Bool", "arg0.dir == EnumStore.Dir.west")
    try expectContains("EnumStore.Ship.byteIsTwo() -> Swift.Bool", "(self.byte & 255) == 2")
    let maybe = try body("EnumStore.Ship.maybeIsSouth() -> Swift.Bool")
    #expect(!maybe.contains("Dir."), Comment(rawValue: maybe))
}

/// An unsigned compare of a no-payload enum's tag admits a set of cases,
/// listed by name: `firstTwo` (`cmp w8, #2; cset lo` over `Odd: Int {
/// five = 5, one = 1, … }`) read `(self.odd & 255) <ᵁ 2`, raw value
/// under 2. The excluded cases are listed when fewer, and more than four
/// either way keeps the number. Only the optimized levels lower to it.
@Test(arguments: ["O", "Osize"])
func anOrderedTagCompareListsItsCasesIfPresent(level: String) async throws {
    guard let bodies = try await enumStoreBodies(level) else { return }
    func expectContains(_ name: String, _ text: String) throws {
        let rendered = try #require(bodies[name], "no \(name)")
        #expect(rendered.contains(text), Comment(rawValue: rendered))
    }
    try expectContains("EnumStore.Ship.firstTwo() -> Swift.Bool",
                       "((self.odd == EnumStore.Odd.five) || (self.odd == EnumStore.Odd.one))")
    try expectContains("EnumStore.Ship.belowTop() -> Swift.Bool", "(self.level != EnumStore.Level.top)")
    try expectContains("EnumStore.atMostHigh(EnumStore.Level) -> Swift.Bool", "(arg0 != EnumStore.Level.top)")
    try expectContains("EnumStore.atLeastHigh(EnumStore.Level) -> Swift.Bool",
                       "((arg0 == EnumStore.Level.high) || (arg0 == EnumStore.Level.top))")
    try expectContains("EnumStore.lowHalf(EnumStore.Wide) -> Swift.Bool", "(arg0 <ᵁ 5)")
    try expectContains("EnumStore.byteBelowThree(EnumStore.Ship) -> Swift.Bool", "<ᵁ 3)")
}

/// A switch over cases whose tags differ only in low bits lowers to a
/// masked compare: `case .w8, .w9` of a ten-case enum is `and w8, w0,
/// #0xfe; cmp w8, #8`, which read `((arg0 & 254) == 8)`, a number, not
/// two cases. The same compare of a UInt8 keeps its number.
@Test(arguments: ["O", "Osize"])
func aMaskedTagCompareListsItsCasesIfPresent(level: String) async throws {
    guard let bodies = try await enumStoreBodies(level) else { return }
    func expectContains(_ name: String, _ text: String) throws {
        let rendered = try #require(bodies[name], "no \(name)")
        #expect(rendered.contains(text), Comment(rawValue: rendered))
    }
    try expectContains("EnumStore.topTwo(EnumStore.Wide) -> Swift.Bool",
                       "((arg0 == EnumStore.Wide.w8) || (arg0 == EnumStore.Wide.w9))")
    try expectContains("EnumStore.notTopTwo(EnumStore.Wide) -> Swift.Bool",
                       "((arg0 != EnumStore.Wide.w8) && (arg0 != EnumStore.Wide.w9))")
    try expectContains("EnumStore.midFour(EnumStore.Wide) -> Swift.Bool",
                       "((arg0 == EnumStore.Wide.w4) || (arg0 == EnumStore.Wide.w5) || (arg0 == EnumStore.Wide.w6) || (arg0 == EnumStore.Wide.w7))")
    try expectContains("EnumStore.byteTopTwo(Swift.UInt8) -> Swift.Bool", "((arg0 & 240) == 48)")
}
