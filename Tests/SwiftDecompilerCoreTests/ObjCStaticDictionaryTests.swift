import Foundation
import Testing
@testable import SwiftDecompilerCore

@Test(arguments: ["O0", "O2", "Os"])
func aStaticStringDictionaryNamesOnlyCompleteLiteralPairsIfPresent(opt: String) async throws {
    let path = "Fixtures/Sample/libObjCStaticDictionary.\(opt).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "di")
    }
    let bodies = Dictionary(uniqueKeysWithValues: functions.map {
        ($0.displayName, [$0.renderStructured(), $0.renderPseudo()])
    })
    for (name, literal) in [
        ("_diOne", "@{@\"k\": @\"v\"}"),
        ("_diTwo", "@{@\"a\": @\"x\", @\"b\": @\"y\"}"),
        ("_diThree", "@{@\"one\": @\"red\", @\"three\": @\"blue\", @\"two\": @\"green\"}"),
    ] {
        for body in try #require(bodies[name]) {
            #expect(body.contains("take:\(literal)"), "\(opt) \(name):\n\(body)")
        }
    }
    for body in try #require(bodies["_diReturn"]) {
        #expect(body.contains("x0 = @{@\"k\": @\"v\"}"), "\(opt):\n\(body)")
    }
    for name in ["_diMixed", "_diMixedKey", "_diEmpty", "_diDynamic"] {
        for body in try #require(bodies[name]) {
            #expect(!body.contains("@{"), "\(opt) \(name):\n\(body)")
        }
    }
}

private func dictionaryNameAfterEditingO2(
    record: Int = 0, edit: (inout Data, Int) throws -> Void
) throws -> String? {
    let path = "Fixtures/Sample/libObjCStaticDictionary.O2.dylib"
    let original = try BinaryLoader.load(path: path)
    let objects = try #require(original.sections.first { $0.sectionName == "__objc_dictobj" })
    let address = UInt64(objects.address) + UInt64(record * 40)
    let offset = Int(try #require(original.fileOffset(of: address)))
    var bytes = try Data(contentsOf: URL(fileURLWithPath: path))
    try edit(&bytes, offset)
    let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("objc-dict-\(UUID().uuidString).dylib")
    try bytes.write(to: temporary)
    defer { try? FileManager.default.removeItem(at: temporary) }
    let image = try BinaryLoader.load(path: temporary.path)
    var resolver = Disassembler.ReferenceResolver(names: [:], stringRanges: [], machO: image,
                                                  demangleSymbol: { _ in nil })
    resolver.fileRanges = FileBackedRanges(standalone: image)
    if let strings = image.sections.first(where: { $0.sectionName == "__cfstring" }) {
        resolver.cfStringRange = UInt64(strings.address)..<(UInt64(strings.address) + UInt64(strings.size))
    }
    return resolver.staticObjCDictionary(at: address)
}

private func replaceDictionaryASCII(_ old: String, with new: String, in data: inout Data) throws {
    let before = Data(old.utf8), after = Data(new.utf8)
    #expect(before.count == after.count)
    let range = try #require(data.range(of: before))
    data.replaceSubrange(range, with: after)
}

@Test func aStaticDictionaryNeedsItsExactClassAndLibraryIfPresent() throws {
    let path = "Fixtures/Sample/libObjCStaticDictionary.O2.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    #expect(try dictionaryNameAfterEditingO2 { _, _ in } == "@{@\"k\": @\"v\"}")
    #expect(try dictionaryNameAfterEditingO2 { data, _ in
        try replaceDictionaryASCII("NSConstantDictionary", with: "NSConstantDictionarX", in: &data)
    } == nil)
    #expect(try dictionaryNameAfterEditingO2 { data, _ in
        try replaceDictionaryASCII("CoreFoundation.framework", with: "CoreFoundatioN.framework", in: &data)
    } == nil)
}

@Test func aStaticDictionaryNeedsVersionCountAndCompleteTablesIfPresent() throws {
    let path = "Fixtures/Sample/libObjCStaticDictionary.O2.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    #expect(try dictionaryNameAfterEditingO2 { data, _ in
        try replaceDictionaryASCII("__objc_dictobj", with: "__objc_dictobX", in: &data)
    } == nil)
    #expect(try dictionaryNameAfterEditingO2 { data, _ in
        try replaceDictionaryASCII("__objc_arraydata", with: "__objc_arraydatX", in: &data)
    } == nil)
    #expect(try dictionaryNameAfterEditingO2 { data, offset in
        data.replaceSubrange(offset + 8 ..< offset + 16, with: Data(repeating: 0, count: 8))
    } == nil)
    #expect(try dictionaryNameAfterEditingO2 { data, offset in
        data.replaceSubrange(offset + 16 ..< offset + 24, with: Data(repeating: 0, count: 8))
    } == nil)
    #expect(try dictionaryNameAfterEditingO2 { data, _ in
        let name = try #require(data.range(of: Data("__objc_dictobj".utf8)))
        data.replaceSubrange(name.lowerBound + 40 ..< name.lowerBound + 48,
                             with: Data([8, 0, 0, 0, 0, 0, 0, 0]))
    } == nil)
    #expect(try dictionaryNameAfterEditingO2 { data, _ in
        let name = try #require(data.range(of: Data("__objc_arraydata".utf8)))
        data.replaceSubrange(name.lowerBound + 40 ..< name.lowerBound + 48,
                             with: Data([8, 0, 0, 0, 0, 0, 0, 0]))
    } == nil)
    // The fourth record's value is an NSNumber in __objc_intobj.
    #expect(try dictionaryNameAfterEditingO2(record: 3) { _, _ in } == nil)
    // Repoint the first key's rebased slot to that NSNumber, leaving the
    // dictionary object and value table valid. The key must decline too.
    let image = try BinaryLoader.load(path: path)
    let table = try #require(image.sections.first { $0.sectionName == "__objc_arraydata" })
    let keySlot = Int(try #require(image.fileOffset(of: UInt64(table.address))))
    let number = try #require(image.sections.first { $0.sectionName == "__objc_intobj" })
    let raw = (0..<8).map { UInt8(truncatingIfNeeded: UInt64(number.address) >> ($0 * 8)) }
    #expect(try dictionaryNameAfterEditingO2 { data, _ in
        data.replaceSubrange(keySlot ..< keySlot + 8, with: Data(raw))
    } == nil)
}

/// The fifth record (`diReturn`, `@{@"k": @"v"}`) owns the last two
/// table slots: keys at end-16, values at end-8. Swapping the two
/// rebase targets (their low 32 bits; each chain's `next` field stays
/// put) puts the keys last, and ending the data section 8 bytes early
/// leaves the values whole and the keys outside it. The key table must
/// fit as the value table must, or the pair borrows bytes past the
/// section (`@{@"v": @"k"}`).
@Test func aStaticDictionaryNeedsItsKeyTableInsideTheDataSectionIfPresent() throws {
    let path = "Fixtures/Sample/libObjCStaticDictionary.O2.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let record = 4
    func swapTargets(_ data: inout Data, _ offset: Int) {
        let keys = offset + 24, values = offset + 32
        let k = data.subdata(in: keys ..< keys + 4), v = data.subdata(in: values ..< values + 4)
        data.replaceSubrange(keys ..< keys + 4, with: v)
        data.replaceSubrange(values ..< values + 4, with: k)
    }
    // Swapped alone, both tables lie inside the section and the pair reads reversed.
    #expect(try dictionaryNameAfterEditingO2(record: record) { data, offset in
        swapTargets(&data, offset)
    } == "@{@\"v\": @\"k\"}")
    #expect(try dictionaryNameAfterEditingO2(record: record) { data, offset in
        swapTargets(&data, offset)
        let name = try #require(data.range(of: Data("__objc_arraydata".utf8)))
        let sizeField = name.lowerBound + 40
        let size = data.subdata(in: sizeField ..< sizeField + 8).withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }
        let shorter = withUnsafeBytes(of: (size - 8).littleEndian) { Data($0) }
        data.replaceSubrange(sizeField ..< sizeField + 8, with: shorter)
    } == nil)
}
