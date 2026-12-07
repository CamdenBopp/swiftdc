import Foundation
import Testing
@testable import SwiftDecompilerCore

@Test(arguments: ["O0", "O2", "Os"])
func aStaticConstantStringArrayNamesOnlyCompleteImmutableLiteralsIfPresent(opt: String) async throws {
    let path = "Fixtures/Sample/libObjCStaticArray.\(opt).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "sa")
    }
    let bodies = Dictionary(uniqueKeysWithValues: functions.map {
        ($0.displayName, [$0.renderStructured(), $0.renderPseudo()])
    })
    for (name, literal) in [("_saOne", "@[@\"a\"]"),
                             ("_saTwo", "@[@\"a\", @\"b\"]")] {
        for body in try #require(bodies[name]) {
            #expect(body.contains("take:\(literal)"), "\(opt) \(name):\n\(body)")
        }
    }
    for body in try #require(bodies["_saReturn"]) {
        #expect(body.contains("x0 = @[@\"a\", @\"b\"]"), "\(opt):\n\(body)")
    }
    for name in ["_saEmpty", "_saDynamic", "_saMixed", "_saDictionary"] {
        for body in try #require(bodies[name]) {
            #expect(!body.contains("@[") || body.contains("@[]"), "\(opt) \(name):\n\(body)")
        }
    }
}

/// Change one item of loader evidence in the actual linked fixture, then
/// ask the resolver directly. These images are never executed.
private func staticArrayNameAfterEditingO2(
    record: Int = 0, edit: (inout Data, Int) throws -> Void
) throws -> String? {
    let path = "Fixtures/Sample/libObjCStaticArray.O2.dylib"
    let original = try BinaryLoader.load(path: path)
    let objects = try #require(original.sections.first { $0.sectionName == "__objc_arrayobj" })
    let address = UInt64(objects.address) + UInt64(record * 24)
    let offset = Int(try #require(original.fileOffset(of: address)))
    var bytes = try Data(contentsOf: URL(fileURLWithPath: path))
    try edit(&bytes, offset)
    let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("objc-array-\(UUID().uuidString).dylib")
    try bytes.write(to: temporary)
    defer { try? FileManager.default.removeItem(at: temporary) }
    let image = try BinaryLoader.load(path: temporary.path)
    var resolver = Disassembler.ReferenceResolver(names: [:], stringRanges: [], machO: image,
                                                  demangleSymbol: { _ in nil })
    resolver.fileRanges = FileBackedRanges(standalone: image)
    if let strings = image.sections.first(where: { $0.sectionName == "__cfstring" }) {
        resolver.cfStringRange = UInt64(strings.address)..<(UInt64(strings.address) + UInt64(strings.size))
    }
    return resolver.staticObjCArray(at: address)
}

private func replaceASCII(_ old: String, with new: String, in data: inout Data) throws {
    let before = Data(old.utf8), after = Data(new.utf8)
    #expect(before.count == after.count)
    let range = try #require(data.range(of: before))
    data.replaceSubrange(range, with: after)
}

@Test func aStaticArrayRequiresItsExactClassAndLibraryIfPresent() throws {
    let path = "Fixtures/Sample/libObjCStaticArray.O2.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    #expect(try staticArrayNameAfterEditingO2 { _, _ in } == "@[@\"a\"]")
    #expect(try staticArrayNameAfterEditingO2 { data, _ in
        try replaceASCII("NSConstantArray", with: "NSConstantArrby", in: &data)
    } == nil)
    #expect(try staticArrayNameAfterEditingO2 { data, _ in
        try replaceASCII("CoreFoundation.framework", with: "CoreFoundatioN.framework", in: &data)
    } == nil)
}

@Test func aStaticArrayRequiresACompleteConstRecordAndStringElementsIfPresent() throws {
    let path = "Fixtures/Sample/libObjCStaticArray.O2.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    #expect(try staticArrayNameAfterEditingO2 { data, _ in
        try replaceASCII("__objc_arrayobj", with: "__objc_arrayobX", in: &data)
    } == nil)
    #expect(try staticArrayNameAfterEditingO2 { data, _ in
        try replaceASCII("__objc_arraydata", with: "__objc_arraydatX", in: &data)
    } == nil)
    #expect(try staticArrayNameAfterEditingO2 { data, offset in
        data.replaceSubrange(offset + 8 ..< offset + 16, with: Data(repeating: 0, count: 8))
    } == nil)
    // Section size lives 40 bytes after its 16-byte name in section_64.
    // These edits leave the record and pointer fixups in file-backed bytes,
    // but put them outside the section that promises their layout.
    #expect(try staticArrayNameAfterEditingO2 { data, _ in
        let name = try #require(data.range(of: Data("__objc_arrayobj".utf8)))
        data.replaceSubrange(name.lowerBound + 40 ..< name.lowerBound + 48,
                             with: Data([8, 0, 0, 0, 0, 0, 0, 0]))
    } == nil)
    #expect(try staticArrayNameAfterEditingO2(record: 1) { data, _ in
        let name = try #require(data.range(of: Data("__objc_arraydata".utf8)))
        data.replaceSubrange(name.lowerBound + 40 ..< name.lowerBound + 48,
                             with: Data([8, 0, 0, 0, 0, 0, 0, 0]))
    } == nil)
    // This record contains @"a" and a tagged NSNumber, so a string-only
    // array must decline even though its own class, count and data are valid.
    #expect(try staticArrayNameAfterEditingO2(record: 2) { _, _ in } == nil)
}
