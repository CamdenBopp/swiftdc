import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L08-c. A formal past the eighth integer register is on the
/// stack, and nothing named it: `ninth(a, …, h, i)` returning i rendered
/// `return ?` at every level. A word-sized integer is the eight bytes at
/// the entry sp, the next one the eight after. stackscalar.swift and
/// stackscalar.s state what each function returns.
private let images = ["libStackScalar.dylib", "libStackScalar.opt.dylib", "libStackScalar.size.dylib"]

private func functions(in image: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
}

/// A function's structured body, one trimmed statement per element.
private func body(_ name: String, in functions: [DisassembledFunction]) throws -> [String] {
    let function = try #require(functions.first {
        $0.displayName.hasPrefix("StackScalar.\(name)(") || $0.displayName.hasPrefix("StackScalar.\(name)<")
    }, "\(name)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst()
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "}" }
}

@Test(arguments: images)
func aWordSizedStackFormalIsNamedIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    #expect(try body("ninthTenth", in: functions) == ["return (arg8 - arg9)"])
    #expect(try body("passNinth", in: functions) == ["StackScalar.note(arg8)", "StackScalar.note(arg1)", "return arg0"])
    // i at 0, the ninth Double at 8, j at 16.
    #expect(try body("aroundDouble", in: functions).last == "return (arg18 - arg8)")
    #expect(try body("throwingNinth", in: functions) == ["StackScalar.note(arg0)", "return arg8"])
    // -Osize reads these three's stack word in an outlined function.
    guard image != "libStackScalar.size.dylib" else { return }
    #expect(try body("ninth", in: functions) == ["StackScalar.note(arg0)", "return arg8"])
    #expect(try body("ninthUnsigned", in: functions) == ["StackScalar.note(arg1)", "return (arg8 ^ 3)"])
    // The generic value's address is the word after i.
    #expect(try body("genericAfter", in: functions) == ["StackScalar.note(arg2)", "return arg8"])
}

/// Past a stack argument that is not a whole word, the next one's offset
/// is not read: each returns a formal no one names.
@Test(arguments: images)
func aStackFormalPastAnotherSizeIsNotNamedIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    for name in ["afterNarrow", "afterTwoNarrow", "afterFloat", "genericBefore"] {
        let lines = try body(name, in: functions)
        #expect(lines.last == "return ?", "\(name): \(lines)")
        #expect(!lines.contains { $0.contains("arg8") || $0.contains("arg9") || $0.contains("arg10") }, "\(name)")
    }
}

/// Which frame word a load reads, in entry-sp coordinates (stackscalar.s).
@Test(arguments: images)
func aLoadReadsTheStackFormalOnlyAtItsOwnWordIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    // Overwritten with b before it is read.
    #expect(try body("overwritten", in: functions) == ["return arg1"])
    // The function's own word below the entry sp, holding c.
    #expect(try body("ownLocal", in: functions) == ["return arg2"])
    // Past a frame record pushed with writeback.
    #expect(try body("pushedFrame", in: functions) == ["return arg8"])
    // The saved x19, holding d.
    #expect(try body("savedPair", in: functions) == ["return arg3"])
    // sp moved by an unknown amount.
    #expect(try body("movedStack", in: functions) == ["return ?"])
}

/// The layout alone: which stack word each spilled formal has.
@Test func stackFormalsAreWordsWhileEveryOneBeforeIsAWord() {
    func stack(_ formals: [String]) -> [String: Int]? {
        let function = DisassembledFunction(
            symbol: "_$s1M1fyyF", demangledName: "M.f(\(formals.joined(separator: ", "))) -> Swift.Int",
            startAddress: 0, instructions: [], source: .symbol)
        return Disassembler.swiftArgumentRegisters(of: function, keepingProvenPrefix: true)?
            .scalars.filter { $0.key.hasPrefix("stack") }
    }
    let ints = Array(repeating: "Swift.Int", count: 8), doubles = Array(repeating: "Swift.Double", count: 8)
    #expect(stack(ints) == [:])
    #expect(stack(ints + ["Swift.Int"]) == ["stack@0": 8])
    #expect(stack(ints + ["Swift.Int", "Swift.Int", "Swift.Int"]) == ["stack@0": 8, "stack@8": 9, "stack@16": 10])
    for word in ["Swift.UInt", "Swift.Int64", "Swift.UInt64"] {
        #expect(stack(ints + [word, "Swift.Int"]) == ["stack@0": 8, "stack@8": 9], "\(word)")
    }
    // A Double on the stack takes its word and is not named.
    #expect(stack(ints + doubles + ["Swift.Double", "Swift.Int"]) == ["stack@8": 17])
    #expect(stack(ints + ["Swift.Int"] + doubles + ["Swift.Double", "Swift.Int"]) == ["stack@0": 8, "stack@16": 18])
    // Anything narrower ends it: the Int after is not placed.
    for narrow in ["Swift.Int8", "Swift.Int16", "Swift.Int32", "Swift.UInt8", "Swift.Bool"] {
        #expect(stack(ints + [narrow, "Swift.Int"]) == [:], "\(narrow)")
        #expect(stack(ints + ["Swift.Int", narrow, "Swift.Int"]) == ["stack@0": 8], "\(narrow)")
    }
    #expect(stack(ints + doubles + ["Swift.Float", "Swift.Int"]) == [:])
    // The registers are untouched by any of it.
    let function = DisassembledFunction(
        symbol: "_$s1M1fyyF", demangledName: "M.f(\((ints + ["Swift.Int8", "Swift.Int"]).joined(separator: ", "))) -> Swift.Int",
        startAddress: 0, instructions: [], source: .symbol)
    #expect(Disassembler.swiftArgumentRegisters(of: function, keepingProvenPrefix: true)?.scalars
        == Dictionary(uniqueKeysWithValues: (0 ..< 8).map { ("x\($0)", $0) }))
}
