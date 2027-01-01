import Demangling
import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A closure's printed name lists its declared parameters and not what it
/// captures, and an unoptimized closure takes each capture in the next
/// argument register. `closure #1 @MainActor @Sendable () -> Swift.Int in
/// Act2.onMain` opens `str x0, [sp, #0x18]`: the header read as a function
/// of nothing while x0 is its input (comparison corpus, actors act2 -Onone,
/// five rows scored interface WRONG).

/// A function named as `mangled` prints, with `words` as its body. The
/// signature is read from the mangled name, as it is for a real image.
private func closure(_ mangled: String, _ words: [UInt32]) throws -> DisassembledFunction {
    let name = try demangleAsNode(mangled).print(using: .default)
    PrintedNameBridge.shared.register(mangled: mangled, printed: name)
    let engine = try #require(CapstoneEngine())
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    return DisassembledFunction(symbol: "_" + mangled, demangledName: name, startAddress: 0x1000, instructions: decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow, branchTarget: $0.branchTarget, detail: $0.detail)
    }, source: .symbol)
}

// closure #1 @Swift.MainActor @Sendable () -> Swift.Int in Act2.onMain(Swift.Int) async -> Swift.Int
private let nullary = "$s4Act26onMainyS2iYaFSiyYbScMYcXEfU_"
// closure #1 (Swift.Int) -> Swift.Int in ClosureCapture.adder(Swift.Int) -> (Swift.Int) -> Swift.Int
private let unary = "$s14ClosureCapture5adderyS2icSiFS2icfU_"
private let addX0X1: UInt32 = 0x8b010000   // add x0, x0, x1
private let doubleX0: UInt32 = 0x8b000000  // add x0, x0, x0
private let setX1: UInt32 = 0xd2800061     // mov x1, #3
private let storeX8: UInt32 = 0xf9000100   // str x0, [x8]
private let call: UInt32 = 0x940003ff      // bl
private let ret: UInt32 = 0xd65f03c0

@Test func aClosureThatReadsMoreRegistersThanItsParametersNamesThem() throws {
    #expect(try closure(nullary, [doubleX0, ret]).closureEntryReadsLine() == "// reads at entry: x0")
    #expect(try closure(unary, [addX0X1, ret]).closureEntryReadsLine() == "// reads at entry: x0, x1")
    #expect(try closure(unary, [addX0X1, ret]).headerNoteLines() == ["// reads at entry: x0, x1"])
}

/// A closure that reads no more than its name declares needs no line.
@Test func aClosureThatReadsOnlyItsParametersNamesNone() throws {
    #expect(try closure(unary, [doubleX0, ret]).closureEntryReadsLine() == nil)
    #expect(try closure(nullary, [ret]).closureEntryReadsLine() == nil)
}

/// A register the closure wrote first is not an input, and nothing is
/// proven past the first call, which may have written it.
@Test func aRegisterWrittenFirstOrReadAfterACallIsNotAnInput() throws {
    #expect(try closure(unary, [setX1, addX0X1, ret]).closureEntryReadsLine() == nil)
    #expect(try closure(nullary, [call, doubleX0, ret]).closureEntryReadsLine() == nil)
}

/// x8 carries an indirect result's address. It is listed with the
/// others and does not by itself make a closure read more than it
/// declares.
@Test func theIndirectResultRegisterIsListedAndNotCounted() throws {
    #expect(try closure(unary, [storeX8, ret]).closureEntryReadsLine() == nil)
    #expect(try closure(nullary, [storeX8, ret]).closureEntryReadsLine() == "// reads at entry: x0, x8")
}

/// Only a closure's own body: a function's name gives all its parameters,
/// and a forwarder's job is to load the captures.
@Test func onlyAClosureNamesItsEntryReads() throws {
    #expect(try closure("$s14ClosureCapture5adderyS2icSiF", [addX0X1, ret]).closureEntryReadsLine() == nil)
    #expect(try closure(unary + "TA", [addX0X1, ret]).closureEntryReadsLine() == nil)
}

/// closurecapture.swift, -Onone: `{ y in y &+ k }` takes y in x0 and the
/// captured k in x1.
@Test func anUnoptimizedClosureNamesItsCaptureRegisterIfPresent() async throws {
    let path = "Fixtures/Sample/libClosureCapture.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let body = try #require(functions.first { $0.displayName.hasPrefix("closure #1 (Swift.Int) -> Swift.Int in ClosureCapture.adder") })
    for text in [body.renderStructured(), body.renderPseudo(), body.render()] {
        #expect(text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.contains("// reads at entry: x0, x1"))
    }
    let forwarder = try #require(functions.first { $0.displayName.hasPrefix("partial apply forwarder for closure #1 (Swift.Int)") })
    #expect(!forwarder.renderStructured().contains("reads at entry"))
}
