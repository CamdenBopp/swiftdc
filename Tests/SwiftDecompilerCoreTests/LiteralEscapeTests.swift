import Testing
import Foundation
@testable import SwiftDecompilerCore

/// A rendered literal must spell its bytes. A small Swift string's bytes and
/// a C string were printed between quotes as they were, so the four
/// characters c, backslash, n, d rendered `"c\nd"`, a newline, and `a"b`
/// rendered `"a"b"`, which does not parse; -Onone interpolations escaped
/// their already-escaped pieces again (`"say \\\"hi\\\" …"`). Every case is
/// in `literal_escapes.swift` (-O and -Onone) or `literal_escapes.m` (-O2).
private func pseudo(_ path: String) async throws -> [String: String]? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    var byName: [String: String] = [:]
    for function in functions {
        byName[function.displayName] = function.renderPseudo()
    }
    return byName
}

private func body(_ functions: [String: String], _ prefix: String) throws -> String {
    let name = try #require(functions.keys.sorted().first { $0.hasPrefix(prefix) }, "no \(prefix)")
    return functions[name] ?? ""
}

@Test func optimizedSwiftLiteralsSpellTheirBytesIfPresent() async throws {
    guard let functions = try await pseudo("Fixtures/Sample/libLiteralEscapes.dylib") else { return }
    // A String slot's small string.
    let quote = try body(functions, "LiteralEscapes.smallQuote(")
    #expect(quote.contains(#"LiteralEscapes.take("a\"b")"#), "\(quote)")
    let backslash = try body(functions, "LiteralEscapes.smallBackslash(")
    #expect(backslash.contains(#"LiteralEscapes.take("c\\nd")"#), "\(backslash)")
    // A large literal, escaped before this change too.
    let large = try body(functions, "LiteralEscapes.largeBackslash(")
    #expect(large.contains(#"LiteralEscapes.take("a long literal with a \\n backslash")"#), "\(large)")
    // A small string read positionally: `String.append` has no layout.
    let appended = try body(functions, "LiteralEscapes.interpolated(")
    #expect(appended.contains(#"" and a \\n slash")"#), "\(appended)")
}

@Test func unoptimizedSwiftLiteralsSpellTheirBytesOnceIfPresent() async throws {
    guard let functions = try await pseudo("Fixtures/Sample/libLiteralEscapes.Onone.dylib") else { return }
    // The C string handed to the literal initializer.
    let backslash = try body(functions, "LiteralEscapes.smallBackslash(")
    #expect(backslash.contains(#"Swift.String.init(_builtinStringLiteral:utf8CodeUnitCount:isASCII:)("c\\nd", 4, 1)"#), "\(backslash)")
    // The interpolation keeps each piece as it rendered.
    let interpolated = try body(functions, "LiteralEscapes.interpolated(")
    #expect(interpolated.contains(#""say \"hi\" \(local_"#), "\(interpolated)")
    #expect(interpolated.contains(#") and a \\n slash""#), "\(interpolated)")
    // So does the literal folded out of its initializer.
    let stored = try body(functions, "LiteralEscapes.storeBackslash(")
    #expect(stored.contains(#"    "c\\nd"\#n"#), "\(stored)")
}

@Test func cAndObjectiveCLiteralsSpellTheirBytesIfPresent() async throws {
    guard let functions = try await pseudo("Fixtures/Sample/libObjCLiteralEscapes.dylib") else { return }
    for (name, call) in [
        ("_cQuote", #"puts("q\"r")"#),
        ("_cBackslash", #"puts("a\\nb")"#),
        ("_cBoth", #"puts("\\\"")"#),
        ("_objcBackslash", #"NSLog(@"x\\y")"#),
    ] {
        let text = try body(functions, name)
        #expect(text.contains(call), "\(name): \(text)")
    }
}

/// The C-string text both readers share, the dyld cache's included: printable
/// ASCII, tab, newline and carriage return, escaped, and cut after 48
/// characters.
@Test func aCStringRendersPrintableEscapedAndCut() {
    #expect(Disassembler.ReferenceResolver.printableLiteralText(#"a\b"c"#) == #"a\\b\"c"#)
    let long = #"\"# + String(repeating: "x", count: 49)
    #expect(Disassembler.ReferenceResolver.printableLiteralText(long) == #"\\"# + String(repeating: "x", count: 47) + "…")
    #expect(Disassembler.ReferenceResolver.printableLiteralText("") == nil)
    #expect(Disassembler.ReferenceResolver.printableLiteralText("a\nb") == #"a\nb"#)
    #expect(Disassembler.ReferenceResolver.printableLiteralText("a\u{1}b") == nil)
}

/// The folds find a call's arguments by scanning its text, and toggled at
/// every `"`, so a literal with one escaped quote (`"q\""`) never closed:
/// -Onone kept `Swift.String.init("q\"", 2, 1)` for `sink = "q\""`, and the
/// whole `DefaultStringInterpolation` sequence for `"q\"\(x)"`.
@Test func aLiteralWithAnEscapedQuoteStillFoldsIfPresent() async throws {
    guard let functions = try await pseudo("Fixtures/Sample/libLiteralEscapes.Onone.dylib") else { return }
    let stored = try body(functions, "LiteralEscapes.storeQuote(")
    #expect(stored.contains(#"    "q\""\#n"#) && !stored.contains("String.init"), "\(stored)")
    let interpolated = try body(functions, "LiteralEscapes.interpolatedQuote(")
    #expect(interpolated.contains(#"return "q\"\(local_"#) && !interpolated.contains("appendLiteral")
            && !interpolated.contains("String.init"), "\(interpolated)")
}

/// -Onone builds a literal from its bytes' address and count. Named as a C
/// string, the address showed only printable ASCII, cut after 48
/// characters: a piece with a control character or a non-ASCII byte showed
/// an address, after which the interpolation fold printed the tail alone
/// (`"\(local_40) done"`), and a long literal printed cut, which the folds
/// took for the string. Read as exactly its count, each is whole.
@Test func anOnoneLiteralIsReadAsItsByteCountIfPresent() async throws {
    guard let functions = try await pseudo("Fixtures/Sample/libLiteralEscapes.Onone.dylib") else { return }
    // Each function but `longStore` returns its interpolation.
    for (name, literal) in [
        ("bell", #"return "\u{7}ring \(local_40) done""#),
        ("middleBell", #"return "x=\(local_48) \u{7} y=\(local_50)""#),
        ("accented", #"return "café \(local_40)""#),
        ("longStore", #""a literal that is longer than forty-eight characters, by a few""#),
        ("longInterp", #"return "a literal that is longer than forty-eight characters: \(local_40)""#),
    ] {
        let text = try body(functions, "LiteralEscapes.\(name)(")
        #expect(text.contains("    \(literal)\n") && !text.contains("DefaultStringInterpolation"), "\(name): \(text)")
    }
}

/// Only Swift's literal initializer reads its pointer as a counted
/// literal: a C call with the same (address, count, 1) shape keeps the
/// address of a C string it cannot print.
@Test func onlyTheLiteralInitializerReadsACountedLiteralIfPresent() async throws {
    guard let functions = try await pseudo("Fixtures/Sample/libObjCLiteralEscapes.dylib") else { return }
    let text = try body(functions, "_cCountLike")
    #expect(text.contains("countLike(0x") && !text.contains(#"\u{7}"#), "\(text)")
}

/// An interpolation fold was tried at every statement, so after a piece it
/// could not read it was retried from the next append, folded the tail
/// alone and consumed the closing `String(stringInterpolation:)`, which then
/// read as the whole string. A run folds only from its start.
@Test func anInterpolationRunFoldsOnlyFromItsStart() {
    let run = [
        "Swift.DefaultStringInterpolation.init(11, 1)",
        "Swift.DefaultStringInterpolation.appendLiteral(Swift.String.init(?, 6, 1))",
        "Swift.DefaultStringInterpolation.appendInterpolation<A where A: Swift.CustomStringConvertible>(local_40)",
        "Swift.DefaultStringInterpolation.appendLiteral(Swift.String.init(\" done\", 5, 1))",
        "Swift.String.init()",
    ]
    #expect(DisassembledFunction.foldSwiftIdioms(run) == run)
    // Read whole, the same run folds.
    var readable = run
    readable[1] = "Swift.DefaultStringInterpolation.appendLiteral(Swift.String.init(\"ring \", 5, 1))"
    #expect(DisassembledFunction.foldSwiftIdioms(readable) == [#""ring \(local_40) done""#])
}

/// A literal's bytes must agree with the `isASCII` flag its initializer
/// passes; no compiler output disagrees, so this has no fixture.
@Test func aLiteralsBytesMustAgreeWithItsASCIIFlag() {
    #expect(Disassembler.ReferenceResolver.bytes(Array("ring".utf8), agreeWithASCIIFlag: true))
    #expect(Disassembler.ReferenceResolver.bytes(Array("café".utf8), agreeWithASCIIFlag: false))
    #expect(!Disassembler.ReferenceResolver.bytes(Array("café".utf8), agreeWithASCIIFlag: true))
    #expect(!Disassembler.ReferenceResolver.bytes(Array("ring".utf8), agreeWithASCIIFlag: false))
}

/// A scalar a reader cannot see is spelled out, and one they can is left:
/// `"a\u{200B}b"` printed raw reads `"ab"`. Both ends of every range, and
/// the scalar on each side of it.
@Test func aLiteralEscapesTheScalarsAReaderCannotSee() throws {
    func escaped(_ value: UInt32) throws -> String {
        Disassembler.ReferenceResolver.escapedLiteralText(String(try #require(Unicode.Scalar(value))))
    }
    let unseen: [UInt32] = [
        0x7F, 0x80, 0x85, 0x9F, 0xA0, 0xAD, 0x34F, 0x61C, 0x115F, 0x1160, 0x1680, 0x17B4, 0x17B5, 0x180E,
        0x2000, 0x200B, 0x200F, 0x2028, 0x202E, 0x202F, 0x205F, 0x2066, 0x206F, 0x2800, 0x3000, 0x3164,
        0xFEFF, 0xFFA0, 0xFFF9, 0xFFFB, 0x13430, 0x1343F, 0x1BCA0, 0x1BCA3, 0x1D173, 0x1D17A,
        0xE0001, 0xE0020, 0xE007F,
    ]
    for value in unseen {
        #expect(try escaped(value) == "\\u{\(String(value, radix: 16))}", "U+\(String(value, radix: 16))")
    }
    let seen: [UInt32] = [
        0x7E, 0xA1, 0xAC, 0xAE, 0x34E, 0x350, 0x61B, 0x61D, 0x115E, 0x1161, 0x167F, 0x1681, 0x17B3, 0x17B6,
        0x180D, 0x180F, 0x1FFF, 0x2010, 0x2027, 0x2030, 0x205E, 0x2070, 0x27FF, 0x2801, 0x2FFF, 0x3001,
        0x3163, 0x3165, 0xFEFE, 0xFF00, 0xFF9F, 0xFFA1, 0xFFF8, 0xFFFC, 0x1342F, 0x13440, 0x1BC9F, 0x1BCA4,
        0x1D172, 0x1D17B, 0xE0000, 0xE0002, 0xE001F, 0xE0080,
        // A combining accent, a variation selector, a letter.
        0x301, 0xFE0F, 0x65E5,
    ]
    for value in seen {
        #expect(try escaped(value) == String(try #require(Unicode.Scalar(value))), "U+\(String(value, radix: 16))")
    }
    #expect(Disassembler.ReferenceResolver.escapedLiteralText("ab\u{202E}cd") == #"ab\u{202e}cd"#)
    #expect(Disassembler.ReferenceResolver.escapedLiteralText("café \u{7}\t") == #"café \u{7}\t"#)
}

/// literal_escapes.swift: the unseen scalars of a small string, of a large
/// one, and of the C string -Onone hands the literal initializer.
@Test func unseenScalarsInSwiftLiteralsAreSpelledOutIfPresent() async throws {
    let small = [
        ("zeroWidth", #""a\u{200b}b""#), ("noBreak", #""a\u{a0}b""#), ("rightToLeft", #""ab\u{202e}cd""#),
        ("nextLine", #""a\u{85}b""#), ("longUnseen", #""a long literal with a zero-width\u{200b}space in it""#),
        ("visible", "\"e\u{301} \u{2764}\u{FE0F} 日本\""),
    ]
    if let functions = try await pseudo("Fixtures/Sample/libLiteralEscapes.dylib") {
        for (name, literal) in small + [("byteOrder", #""\u{feff}x""#)] {
            let text = try body(functions, "LiteralEscapes.\(name)(")
            #expect(text.contains("LiteralEscapes.take(\(literal))"), "\(name): \(text)")
        }
    }
    if let functions = try await pseudo("Fixtures/Sample/libLiteralEscapes.Onone.dylib") {
        for (name, literal) in small {
            let text = try body(functions, "LiteralEscapes.\(name)(")
            #expect(text.contains("utf8CodeUnitCount:isASCII:)(\(literal), "), "\(name): \(text)")
        }
    }
}

/// A literal that begins with a byte order mark keeps it: the C string
/// -Onone hands the initializer is four bytes, and it rendered `"x"`.
@Test func aLeadingByteOrderMarkIsKeptIfPresent() async throws {
    guard let functions = try await pseudo("Fixtures/Sample/libLiteralEscapes.Onone.dylib") else { return }
    let text = try body(functions, "LiteralEscapes.byteOrder(")
    #expect(text.contains(#"utf8CodeUnitCount:isASCII:)("\u{feff}x", 4, 0)"#), "\(text)")
}
