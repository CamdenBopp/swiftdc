import Testing
import Foundation
import MachOKit
@testable import SwiftDecompilerCore

/// Sprint 217 (X03). `xrefs --string <text>` lists where a C string
/// literal's address is formed, where it sits in an argument register at
/// a call, where its first byte is read, and the data slots that hold its
/// address with their loads (strxrefs.c, strxrefsraw.s). Nothing answered
/// who refers to a string.
private func stringIndex(_ image: String, _ text: String) throws -> (MachOFile, Disassembler, StringCrossReferences.Index)? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let machO = try BinaryLoader.load(path: path)
    let disassembler = Disassembler()
    return (machO, disassembler, StringCrossReferences.index(of: text, in: machO, disassembler: disassembler))
}

private func stringReport(_ image: String, _ text: String, json: Bool = false) async throws -> String? {
    guard let (machO, disassembler, index) = try stringIndex(image, text) else { return nil }
    let functions = await withStableDependencies {
        await disassembler.disassembleStreaming(machO: machO) { StringCrossReferences.references(of: $0, index: index) }
    }
    // Addresses move with the fixture's layout; the report's shape does not.
    return StringCrossReferences.render(needle: text, index: index, functions: functions, json: json)
        .replacingOccurrences(of: "0x[0-9a-f]+", with: "0xN", options: .regularExpression)
}

/// Each kind of reference under its own heading, and the same text at a
/// second address as its own string. Not listed: `suffixDirect` (an
/// address inside the string), `writesString`'s store, `setsPointer` and
/// `addressOfPointer` (the slot written and addressed, not loaded),
/// `loadsOther` (another string's slot), `longer` and `prefixed` (other
/// strings), `otherObject` (another string's object), `loadsObject` (a
/// slot holding the object's address).
@Test func aStringsReferencesAreListedByKindIfPresent() async throws {
    guard let report = try await stringReport("libStrXrefs.dylib", "audit unique") else { return }
    #expect(report == """
    "audit unique"  0xN  (__TEXT,__cstring)
      address formed (4):
        0xN  _passes
        0xN  _forms
        0xN  _twoUses
        0xN  _callsThenAdds
      in an argument register at a call (3):
        0xN  _passes  x0 at puts
        0xN  _twoUses  x0 at puts
        0xN  _callsThenAdds  x0 at puts
      bytes read (1):
        0xN  _twoUses
      data slots holding its address (2):
        0xN  (__DATA_CONST,__cfstring)
        0xN  gPointer  (__DATA,__data)
      loads of those slots (1):
        0xN  _loadsPointer
      constant string objects built on it (1):  0xN
      object address formed (2):
        0xN  _objectFormed
        0xN  _objectPassed
      object in an argument register at a call (1):
        0xN  _objectPassed  x0 at CFShow

    "audit unique"  0xN  (__TEXT,__strxcopy)
      address formed (3):
        0xN  _secondCopy
        0xN  _suffix
        0xN  _writesString
      in an argument register at a call (0):
      bytes read (0):
      data slots holding its address (0):
      loads of those slots (0):
      constant string objects built on it (0):
      object address formed (0):
      object in an argument register at a call (0):

    \(StringCrossReferences.footer)
    """)
}

/// A constant string object is the 32-byte record whose third word is the
/// slot and whose fourth is the string's length. A slot at another word,
/// below the section, in a cut-off record, or in a record of another
/// length is no object.
@Test func aConstantStringObjectIsARecordOfTheStringsLength() {
    var records = [UInt8](repeating: 0, count: 64)
    records[32 + 24] = 12
    func object(_ slot: UInt64, length: Int = 12, _ bytes: [UInt8]? = nil) -> UInt64? {
        StringCrossReferences.objectAddress(ofSlot: slot, sectionStart: 0x4000, records: bytes ?? records, length: length)
    }
    #expect(object(0x4030) == 0x4020)
    #expect(object(0x4030, length: 5) == nil)
    #expect(object(0x4010) == nil)
    #expect(object(0x4028) == nil)
    // A slot at another word whose "length" would read 12.
    var shifted = records
    shifted[24 + 24] = 12
    #expect(object(0x4028, shifted) == nil)
    #expect(object(0x3ff0) == nil)
    #expect(object(0x4030, Array(records.prefix(60))) == nil)
    records[32 + 25] = 1
    #expect(object(0x4030) == nil)
    #expect(object(0x4030, length: 268) == 0x4020)
}

/// A longer string is its own string, with its own slot.
@Test func aLongerStringIsAnotherStringIfPresent() async throws {
    guard let report = try await stringReport("libStrXrefs.dylib", "audit unique!") else { return }
    #expect(report == """
    "audit unique!"  0xN  (__TEXT,__cstring)
      address formed (1):
        0xN  _longer
      in an argument register at a call (1):
        0xN  _longer  x0 at puts
      bytes read (0):
      data slots holding its address (2):
        0xN  (__DATA_CONST,__cfstring)
        0xN  gOther  (__DATA,__data)
      loads of those slots (1):
        0xN  _loadsOther
      constant string objects built on it (1):  0xN
      object address formed (1):
        0xN  _otherObject
      object in an argument register at a call (1):
        0xN  _otherObject  x0 at CFShow

    \(StringCrossReferences.footer)
    """)
    // Only the matched string's slot is indexed.
    let index = try #require(try stringIndex("libStrXrefs.dylib", "audit unique")).2
    #expect(index.slots.values.map(\.names).sorted { $0.count < $1.count } == [[], ["gPointer"]])
    #expect(index.objects.count == 1)
    #expect(index.strings.count == 2)
}

/// A text inside other strings is no string: the answer names up to five
/// that contain it, each once. An image with no C string section says so.
@Test func aTextThatIsNoStringSaysWhyIfPresent() async throws {
    guard let inside = try await stringReport("libStrXrefs.dylib", "unique") else { return }
    #expect(inside == "// No C string is exactly the text given, among 7 in the image's C string sections. "
            + "Containing it: \"audit unique\", \"audit unique!\", \"an audit unique\", \"unique a\", \"unique b\".")
    // The second "audit unique" is the same text: named once.
    #expect(try await stringReport("libStrXrefs.dylib", "audit uniqu")
            == "// No C string is exactly the text given, among 7 in the image's C string sections. "
            + "Containing it: \"audit unique\", \"audit unique!\", \"an audit unique\".")
    #expect(try await stringReport("libStrXrefs.dylib", "no such text")
            == "// No C string is exactly the text given, among 7 in the image's C string sections.")
    guard let none = try await stringReport("libGlobalData.dylib", "unique") else { return }
    #expect(none == "// No string matched: the image has no C string section.")
}

@Test func theStringReportHasAJSONFormIfPresent() async throws {
    guard let text = try await stringReport("libStrXrefs.dylib", "audit unique", json: true) else { return }
    let rows = try jsonPayload(text, "strings", schema: .xrefsString)
    #expect(rows.count == 2)
    let first = try #require(rows.first)
    #expect(first["text"] as? String == "audit unique")
    #expect(first["section"] as? String == "__TEXT,__cstring")
    func functions(_ key: String) -> [String]? { (first[key] as? [[String: Any]])?.compactMap { $0["function"] as? String } }
    #expect(functions("addresses") == ["_passes", "_forms", "_twoUses", "_callsThenAdds"])
    #expect(functions("reads") == ["_twoUses"])
    #expect(functions("slotLoads") == ["_loadsPointer"])
    let arguments = try #require(first["arguments"] as? [[String: String]])
    #expect(arguments.map { "\($0["function"] ?? "") \($0["use"] ?? "")" }
            == ["_passes x0 at puts", "_twoUses x0 at puts", "_callsThenAdds x0 at puts"])
    let slots = try #require(first["slots"] as? [[String: Any]])
    #expect(slots.map { $0["names"] as? [String] } == [[], ["gPointer"]])
    #expect(slots.map { $0["section"] as? String } == ["__DATA_CONST,__cfstring", "__DATA,__data"])
    #expect((first["objects"] as? [String])?.count == 1)
    #expect(functions("objectAddresses") == ["_objectFormed", "_objectPassed"])
    let objectArguments = try #require(first["objectArguments"] as? [[String: String]])
    #expect(objectArguments.map { "\($0["function"] ?? "") \($0["use"] ?? "")" } == ["_objectPassed x0 at CFShow"])
    #expect((rows.last?["objects"] as? [String]) == [])
    let none = try #require(try await stringReport("libStrXrefs.dylib", "no such text", json: true))
    #expect(try jsonPayload(none, "strings", schema: .xrefsString).isEmpty)
}

/// The command path: the same report through the built binary, and
/// `--string` refused beside another query or with no text.
@Test func theXrefsCommandAnswersAStringQueryIfPresent() async throws {
    let binary = URL(fileURLWithPath: ".build/debug/swiftdc")
    let fixture = "Fixtures/Sample/libStrXrefs.dylib"
    guard FileManager.default.fileExists(atPath: binary.path), FileManager.default.fileExists(atPath: fixture) else { return }
    func run(_ arguments: [String]) throws -> (status: Int32, output: String) {
        let pipe = Pipe()
        let process = Process()
        process.executableURL = binary
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
    let answer = try run(["xrefs", fixture, "--string", "audit unique"])
    #expect(answer.status == 0)
    let expected = try #require(try await stringReport("libStrXrefs.dylib", "audit unique"))
    #expect(answer.output.replacingOccurrences(of: "0x[0-9a-f]+", with: "0xN", options: .regularExpression)
        .trimmingCharacters(in: .newlines) == expected)
    let unknown = try run(["xrefs", fixture, "--string", "unique"])
    #expect(unknown.status == 0)
    #expect(unknown.output.hasPrefix("// No C string is exactly the text given"))
    #expect(try run(["xrefs", fixture, "--string", "audit unique", "--unreferenced"]).status != 0)
    #expect(try run(["xrefs", fixture, "--string", "audit unique", "-f", "passes"]).status != 0)
    #expect(try run(["xrefs", fixture, "--string", "audit unique", "--data", "g"]).status != 0)
    #expect(try run(["xrefs", fixture, "--string", "audit unique", "--selector", "x"]).status != 0)
    #expect(try run(["xrefs", fixture, "--string", ""]).status != 0)
}
