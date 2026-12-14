import Foundation
import Testing
@testable import SwiftDecompilerCore

/// stringreceiverlabel.swift states each body's behaviour.
private let levels = ["Onone", "O", "Osize"]

/// An imported `String.hasPrefix` takes its receiver's two words after its
/// formal's. The receiver was listed last with no label, so
/// `"prefix-literal-long".hasPrefix(s)` read `hasPrefix(?,
/// "prefix-literal-long")` and nothing said which side was `self`.
@Test(arguments: levels)
func anImportedStringReceiverIsLabelledIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libStringReceiverLabel.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func views(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName.hasPrefix("ReceiverLabel.\(name)(") }, "no \(name)")
        return [function.renderStructured(), function.renderPseudo()]
    }
    // -Onone builds each literal with the String initializer.
    func literal(_ text: String) -> String {
        level == "Onone"
            ? "Swift.String.init(_builtinStringLiteral:utf8CodeUnitCount:isASCII:)(\"\(text)\", \(text.utf8.count), 1)"
            : "\"\(text)\""
    }
    let expected = [
        "hpBoth": "Swift.String.hasPrefix(self: ?, ?)",
        "hpLitSelf": "Swift.String.hasPrefix(self: \(literal("prefix-literal-long")), ?)",
        "hpLitArg": "Swift.String.hasPrefix(self: ?, \(literal("prefix-literal-long")))",
        "hpSmallArg": "Swift.String.hasPrefix(self: ?, \(literal("pre")))",
        // The receiver is one call's whole String, bound once.
        "hpResultSelf": "Swift.String.hasPrefix(self: r0, \(literal("pre")))",
    ]
    for (name, line) in expected {
        for text in try views(name) { #expect(text.contains(line), "\(level) \(name):\n\(text)") }
    }
    // The receiver's literal is spelled once, in the call: unconsumed, its
    // initializer also printed as a statement of its own at -Onone.
    for name in ["hpLitSelf", "hpBoundLit"] {
        for text in try views(name) {
            #expect(text.components(separatedBy: "prefix-literal-long").count == 2, "\(level) \(name):\n\(text)")
        }
    }
    // A call whose result is named keeps the label too.
    for text in try views("hpBoundLit") {
        #expect(text.contains("let r0 = Swift.String.hasPrefix(self: \(literal("prefix-literal-long")), ?)"),
                Comment(rawValue: text))
    }
    for text in try views("hpResultSelf") {
        #expect(text.contains("let r0 = ReceiverLabel.makeText(arg0)"), Comment(rawValue: text))
        #expect(text.components(separatedBy: "makeText(").count == 2, Comment(rawValue: text))
    }
    // Controls: an in-image struct's receiver keeps its two words, and a
    // method that takes only a receiver gains no argument.
    for text in try views("pairScaled") {
        #expect(text.contains("ReceiverLabel.Pair.scaled(self: (\(level == "Onone" ? "?, ?" : "3, 4")), arg0)"),
                Comment(rawValue: text))
    }
    // A Pair whose words spell the small string "pre" stays a pair of words.
    if level != "Onone" {
        for text in try views("pairLikeSmallString") {
            #expect(text.contains("ReceiverLabel.Pair.scaled(self: (0x657270, 0xe300000000000000), arg0)"),
                    Comment(rawValue: text))
        }
        // The receiver is a stored String of self.
        let starts = try #require(functions.first { $0.displayName.hasPrefix("ReceiverLabel.Holder.starts(") })
        for text in [starts.renderStructured(), starts.renderPseudo()] {
            #expect(text.contains("Swift.String.hasPrefix(self: self.name, \"pre\")"), Comment(rawValue: text))
        }
    }
}

/// The other nonmutating String methods of libswiftCore take their
/// receiver after their formals the same way: `s.lowercased()` read
/// `Swift.String.lowercased()`, a call of nothing, and `s.hasSuffix(t)`
/// listed one word less than it reads.
@Test(arguments: levels)
func anImportedStringMethodsReceiverIsLabelledIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libStringReceiverLabel.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let expected = [
        "lower": "Swift.String.lowercased(self: ?)",
        "upper": "Swift.String.uppercased(self: ?)",
        "hsBoth": "Swift.String.hasSuffix(self: ?, ?)",
    ]
    for (name, line) in expected {
        let function = try #require(functions.first { $0.displayName.hasPrefix("ReceiverLabel.\(name)(") }, "no \(name)")
        for text in [function.renderStructured(), function.renderPseudo()] {
            #expect(text.contains(line), "\(level) \(name):\n\(text)")
        }
    }
}

/// Only libswiftCore's own String methods have that layout: a library
/// exporting the same symbol is not the standard library.
@Test func onlyLibswiftCoresStringMethodsTakeTheReceiverAfterTheFormals() {
    func words(_ symbol: String, _ library: String) -> Int? {
        Disassembler.ImportedFunctionReference(rawSymbol: symbol, libraryName: library).stringReceiverFormalWords
    }
    #expect(words("_$sSS10lowercasedSSyF", "/usr/lib/swift/libswiftCore.dylib") == 0)
    #expect(words("_$sSS9hasSuffixySbSSF", "@rpath/libswiftCore.dylib") == 2)
    #expect(words("_$sSS10lowercasedSSyF", "@rpath/libOther.dylib") == nil)
    // A mutating method is not listed: its receiver is in x20.
    #expect(words("_$sSS6appendyySSF", "/usr/lib/swift/libswiftCore.dylib") == nil)
}
