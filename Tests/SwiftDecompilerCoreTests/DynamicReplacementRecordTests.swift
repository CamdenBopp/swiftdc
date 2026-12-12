import Foundation
import Testing
@testable import SwiftDecompilerCore

/// `@_dynamicReplacement(for:)` is in no symbol: the image's replacement
/// records (`__swift5_replace`) are the only statement of which
/// declaration a replacement replaces. dynreplprovider.swift names its
/// key through an import, dynreplsame.swift directly.

private let replacementNote = "[dynamic replacement record]"

private let replacements: [String: [String: String]] = [
    "libDynReplProvider.O.dylib": [
        "DynReplProvider.replacedValue(Swift.Int) -> Swift.Int": "DynReplBase.value(Swift.Int) -> Swift.Int",
    ],
    "libDynReplProvider.Onone.dylib": [
        "DynReplProvider.replacedValue(Swift.Int) -> Swift.Int": "DynReplBase.value(Swift.Int) -> Swift.Int",
    ],
    "libDynReplSame.O.dylib": [
        "DynReplSame.sameReplaced(Swift.Int) -> Swift.Int": "DynReplSame.same(Swift.Int) -> Swift.Int",
        "DynReplSame.twiceReplaced(Swift.Int) -> Swift.Int": "DynReplSame.twice(Swift.Int) -> Swift.Int",
    ],
    "libDynReplSame.Onone.dylib": [
        "DynReplSame.sameReplaced(Swift.Int) -> Swift.Int": "DynReplSame.same(Swift.Int) -> Swift.Int",
        "DynReplSame.twiceReplaced(Swift.Int) -> Swift.Int": "DynReplSame.twice(Swift.Int) -> Swift.Int",
    ],
    // The replaced image holds no record: nothing is said of any function.
    "libDynReplBase.O.dylib": [:],
    "libDynReplBase.Onone.dylib": [:],
]

@Test(arguments: replacements.keys.sorted())
func aReplacementSaysWhichDeclarationItReplacesIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let expected = try #require(replacements[image])
    let machO = try BinaryLoader.load(path: path)
    let whole = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let stream = await withStableDependencies {
        await Disassembler().disassembleStreaming(machO: machO, transform: { $0 })
    }
    for (label, functions) in [("whole", whole), ("stream", stream)] {
        for function in functions {
            let line = expected[function.displayName].map { "// replaces \($0)  \(replacementNote)" }
            for view in [function.renderStructured(), function.renderPseudo(), function.render()] {
                let notes = view.components(separatedBy: "\n").filter { $0.contains(replacementNote) }
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                #expect(notes == (line.map { [$0] } ?? []), "\(label) \(function.displayName):\n\(view)")
            }
        }
        #expect(Set(functions.map(\.displayName)).isSuperset(of: expected.keys), "\(label)")
        // The JSON carries the same relation, and only for a replacement.
        let values = try #require(
            JSONSerialization.jsonObject(with: Data(functions.jsonString().utf8)) as? [[String: Any]])
        let said = Dictionary(values.compactMap { value in
            (value["replaces"] as? String).flatMap { replaced in (value["name"] as? String).map { ($0, replaced) } }
        }, uniquingKeysWith: { first, _ in first })
        #expect(said == expected, "\(label)")
        #expect(values.filter { $0["replaces"] != nil }.count == expected.count, "\(label)")
    }
    for name in expected.keys.sorted() {
        let filtered = try await withStableDependencies {
            try await Disassembler().disassemble(path: path, functionFilter: name)
        }
        let function = try #require(filtered.first { $0.displayName == name })
        #expect(function.renderStructured().contains("// replaces \(try #require(expected[name]))"))
    }
}

/// dynreplsame.swift's section and scope, word for word, with the second
/// key made indirect: two descriptors behind one scope.
private let sameWords: [UInt64: UInt32] = [
    0x760: 0, 0x764: 1, 0x768: 0xffff_ffd0, 0x76c: 0,                 // the list: one scope, at 0x738
    0x738: 0, 0x73c: 2,                                                // the scope: two descriptors
    0x740: 0xffff_ffe0, 0x744: 0xffff_ff34, 0x748: 0x78d8, 0x74c: 0,   // key 0x720, code 0x678, entry 0x8020
    0x750: 0xffff_ffd9, 0x754: 0xffff_ff6c, 0x758: 0x78d8, 0x75c: 1,   // key slot 0x728, code 0x6c0, entry 0x8030
]

@Test func theRecordsAreReadAsTheRuntimeWalksThem() throws {
    let records = try #require(DynamicReplacementRecords.records(sectionStart: 0x760, sectionSize: 16) { sameWords[$0] })
    #expect(records == [
        DynamicReplacementRecord(key: 0x720, keyIsIndirect: false, function: 0x678, chainEntry: 0x8020, flags: 0),
        DynamicReplacementRecord(key: 0x728, keyIsIndirect: true, function: 0x6c0, chainEntry: 0x8030, flags: 1),
    ])
}

/// A count that runs past what the image holds claims nothing.
@Test func aMalformedListClaimsNothing() {
    // Three scopes declared in a section that holds one, each readable.
    var words = sameWords
    words[0x764] = 3
    words[0x770] = 0xffff_ffc8
    words[0x778] = 0xffff_ffc0
    #expect(DynamicReplacementRecords.records(sectionStart: 0x760, sectionSize: 16) { words[$0] } == nil)
    // A section too small for its header.
    #expect(DynamicReplacementRecords.records(sectionStart: 0x760, sectionSize: 4) { sameWords[$0] } == nil)
    // A descriptor word that cannot be read.
    for missing in [0x73c, 0x740, 0x744, 0x748, 0x74c, 0x768] as [UInt64] {
        var words = sameWords
        words[missing] = nil
        #expect(DynamicReplacementRecords.records(sectionStart: 0x760, sectionSize: 16) { words[$0] } == nil,
                "\(String(missing, radix: 16))")
    }
    // A descriptor count no image has, every word of it readable.
    let over = DynamicReplacementRecords.maximumDescriptorsPerScope + 1
    #expect(DynamicReplacementRecords.records(sectionStart: 0x760, sectionSize: 16) {
        $0 == 0x73c ? over : (sameWords[$0] ?? 0)
    } == nil)
}

@Test func onlyAKeySymbolNamesADeclaration() {
    let key = "dynamically replaceable key for M.f() -> ()"
    #expect(DynamicReplacementRecords.declaration(ofKeySymbol: "_$s1M1fyyFTx") { _ in key } == "M.f() -> ()")
    // The link entry beside it is no key, whatever it demangles to.
    #expect(DynamicReplacementRecords.declaration(ofKeySymbol: "_$s1M1fyyFTX") { _ in key } == nil)
    #expect(DynamicReplacementRecords.declaration(ofKeySymbol: "_$s1M1fyyFTx") { _ in "M.f() -> ()" } == nil)
    #expect(DynamicReplacementRecords.declaration(ofKeySymbol: "_$s1M1fyyFTx") { _ in nil } == nil)
}

@Test func disagreeingOrUnnamedRecordsNameNothing() {
    func record(_ key: UInt64, _ function: UInt64) -> DynamicReplacementRecord {
        DynamicReplacementRecord(key: key, keyIsIndirect: false, function: function, chainEntry: 0, flags: 0)
    }
    let names: [UInt64: String] = [1: "M.a()", 2: "M.b()"]
    let records = [record(1, 0x10), record(2, 0x20), record(1, 0x30), record(2, 0x30), record(1, 0x40),
                   record(9, 0x40), record(9, 0x50), record(2, 0x60), record(2, 0x60)]
    #expect(DynamicReplacementRecords.declarations(of: records) { names[$0.key] }
        == [0x10: "M.a()", 0x20: "M.b()", 0x60: "M.b()"])
    let symbols: [(address: UInt64, name: String)] = [(0x10, "a"), (0x20, "b"), (0x20, "c"), (0x30, "d"), (0x30, "d")]
    #expect(DynamicReplacementRecords.unambiguous(symbols) == [0x10: "a", 0x30: "d"])
}

@Test func onlyAWordOfTheTextSegmentIsRead() {
    let sections: [(segment: String, address: UInt64, size: UInt64)] = [
        ("__TEXT", 0x700, 0x10), ("__DATA", 0x8000, 0x40), ("__TEXT", 0x900, 2),
    ]
    #expect(DynamicReplacementRecords.isTextWord(0x700, sections: sections))
    #expect(DynamicReplacementRecords.isTextWord(0x70c, sections: sections))
    #expect(!DynamicReplacementRecords.isTextWord(0x70d, sections: sections))
    #expect(!DynamicReplacementRecords.isTextWord(0x6ff, sections: sections))
    #expect(!DynamicReplacementRecords.isTextWord(0x8000, sections: sections))
    #expect(!DynamicReplacementRecords.isTextWord(0x900, sections: sections))
}

/// Every rebuild of a function keeps what it replaces.
@Test func everyRebuildKeepsTheReplacedDeclaration() throws {
    let engine = try #require(CapstoneEngine())
    let decoded = try #require(engine.disassemble(Data([0xc0, 0x03, 0x5f, 0xd6]), address: 0x1000).first)
    let ret = Instruction(address: decoded.address, text: decoded.text, controlFlow: decoded.controlFlow,
                          branchTarget: decoded.branchTarget, detail: decoded.detail)
    var function = DisassembledFunction(symbol: "sub_1000", demangledName: nil, startAddress: 0x1000,
        instructions: [ret], source: .address)
    function.replacedDeclaration = "M.f() -> ()"
    #expect(function.replacingInstructions([ret]).replacedDeclaration == "M.f() -> ()")
    #expect(function.replacingInstructionPayload([ret]).replacedDeclaration == "M.f() -> ()")
    #expect(function.retainingCFG(function.controlFlowGraph).replacedDeclaration == "M.f() -> ()")
    #expect(function.attachingSwitchTargets([:]).replacedDeclaration == "M.f() -> ()")
    #expect(function.renderStructured().contains("// replaces M.f() -> ()  [dynamic replacement record]"))
}
