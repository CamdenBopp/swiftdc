import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L08-a. The general and the floating-point registers fill
/// independently, so a scalar that goes to the stack because its own bank
/// is full does not move a later scalar of the other bank. The entry
/// layout stopped at the first formal that did not fit, and
/// `nineIntsThenDouble(…, _ x: Double) { x + 0.5 }` was `return ?` with
/// x sitting in v0. bankspill.swift states each function's result.
private let images = ["libBankSpill.dylib", "libBankSpill.opt.dylib", "libBankSpill.size.dylib"]

@Test(arguments: images)
func aScalarOfTheOtherBankKeepsItsRegisterPastASpillIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func result(_ name: String) throws -> String {
        let function = try #require(functions.first { $0.displayName.hasPrefix("BankSpill.\(name)(") }, "\(name) in \(image)")
        return try #require(function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.last { $0.hasPrefix("return") }, "\(name) in \(image)")
    }
    #expect(try result("nineIntsThenDouble") == "return (arg9 + 0.5)")
    #expect(try result("nineDoublesThenInt") == "return (arg9 + 3)")
    // Two Ints on the stack: the Doubles are v0 and v1.
    #expect(try result("tenIntsThenTwoDoubles") == "return (arg10 - arg11)")
    // A stack Int between the two Doubles moves neither.
    #expect(try result("doubleIntDouble") == "return (arg9 * arg11)")
    // The full bank's own registers are where they were.
    #expect(try ["return (Double(arg7) + arg9)", "return (arg9 + Double(arg7))"].contains(result("lastRegisterAndOther")))
    // The Int on the stack is its word at the entry sp (sprint L08-c).
    #expect(try result("ninth") == "return arg8")
    // A composite past the spill, one that would fit the other bank
    // included, with the Double after it.
    for name in ["nineIntsThenPair", "nineIntsPairDouble", "nineIntsThenVec"] {
        #expect(try result(name) == "return ?", "\(image) \(name)")
    }
    // Nothing spills.
    #expect(try result("eightIntsThenDouble") == "return (arg8 + 0.25)")
    // The three bodies sprintnative.c runs: 53 for k = 6, 11 for p = 5
    // and q = 4, 9.0 for x = 2.25 (SprintNativeOracleTests).
    #expect(try ["return ((7 * arg9) + 11)", "return (((arg9 << 3) - arg9) + 11)"].contains(result("leafDoublesThenInt")))
    #expect(try ["return ((3 * arg9) - arg10)", "return ((arg9 + (arg9 << 1)) - arg10)"].contains(result("leafTwoInts")))
    #expect(try result("leafIntsThenDouble") == "return (arg9 * 4.0)")
}

/// The layout on its own: which register each formal has, and that a
/// call's layout, which must be whole, still declines.
@Test func onlyAnEntryPlacesFormalsPastASpill() {
    func registers(_ formals: [String], result: String, entry: Bool = true) -> [String: Int]? {
        let function = DisassembledFunction(
            symbol: "_$s1M1fyyF", demangledName: "M.f(\(formals.joined(separator: ", "))) -> \(result)",
            startAddress: 0, instructions: [], source: .symbol)
        return Disassembler.swiftArgumentRegisters(of: function, keepingProvenPrefix: entry)?.scalars
    }
    let ints = Array(repeating: "Swift.Int", count: 9), doubles = Array(repeating: "Swift.Double", count: 9)
    func bank(_ prefix: String, _ count: Int) -> [String: Int] {
        Dictionary(uniqueKeysWithValues: (0 ..< count).map { ("\(prefix)\($0)", $0) })
    }
    #expect(registers(ints + ["Swift.Double"], result: "Swift.Double") == bank("x", 8).merging(["v0": 9, "stack@0": 8]) { a, _ in a })
    #expect(registers(doubles + ["Swift.Int"], result: "Swift.Int") == bank("v", 8).merging(["x0": 9]) { a, _ in a })
    // Each scalar past the spill takes the next register of its own bank,
    // and one of the full bank takes none.
    #expect(registers(ints + ["Swift.Double", "Swift.Int", "Swift.Double"], result: "Swift.Double")
        == bank("x", 8).merging(["v0": 9, "v1": 11, "stack@0": 8, "stack@8": 10]) { a, _ in a })
    // A String past the spill is two stack words (sprint L08-d), and the
    // Double after it is still v0.
    #expect(registers(ints + ["Swift.String", "Swift.Double"], result: "Swift.Double")
        == bank("x", 8).merging(["stack@0": 8, "v0": 10]) { a, _ in a })
    // After seven Ints it is x7 and the first stack word: the Int after
    // it is the second.
    #expect(registers(Array(ints.prefix(7)) + ["Swift.String", "Swift.Int"], result: "Swift.Int")
        == bank("x", 7).merging(["stack@8": 8]) { a, _ in a })
    // Any other formal that is not a scalar ends the layout there.
    #expect(registers(ints + ["Swift.Int?", "Swift.Double"], result: "Swift.Double")
        == bank("x", 8).merging(["stack@0": 8]) { a, _ in a })
    // A call's layout is whole or nothing.
    #expect(registers(ints + ["Swift.Double"], result: "Swift.Double", entry: false) == nil)
    #expect(registers(doubles + ["Swift.Int"], result: "Swift.Int", entry: false) == nil)
    #expect(registers(Array(ints.prefix(7)) + ["Swift.String"], result: "Swift.Int", entry: false) == nil)
}
