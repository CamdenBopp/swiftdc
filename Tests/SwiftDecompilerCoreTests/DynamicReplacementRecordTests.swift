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
        "DynReplSame.Holder.getReplaced() -> Swift.Int": "DynReplSame.Holder.get() -> Swift.Int",
        "DynReplSame.riskyReplaced(Swift.Int) throws -> Swift.Int": "DynReplSame.risky(Swift.Int) throws -> Swift.Int",
    ],
    "libDynReplSame.Onone.dylib": [
        "DynReplSame.sameReplaced(Swift.Int) -> Swift.Int": "DynReplSame.same(Swift.Int) -> Swift.Int",
        "DynReplSame.twiceReplaced(Swift.Int) -> Swift.Int": "DynReplSame.twice(Swift.Int) -> Swift.Int",
        "DynReplSame.Holder.getReplaced() -> Swift.Int": "DynReplSame.Holder.get() -> Swift.Int",
        "DynReplSame.riskyReplaced(Swift.Int) throws -> Swift.Int": "DynReplSame.risky(Swift.Int) throws -> Swift.Int",
    ],
    // dynreplasync.swift: the async record holds an async function pointer.
    "libDynReplAsync.O.dylib": [
        "DynReplAsync.fetchReplaced(Swift.Int) async -> Swift.Int": "DynReplAsync.fetch(Swift.Int) async -> Swift.Int",
        "DynReplAsync.Box.slotReplaced.read : Swift.Int": "DynReplAsync.Box.slot.read : Swift.Int",
        "DynReplAsync.Box.slotReplaced.modify : Swift.Int": "DynReplAsync.Box.slot.modify : Swift.Int",
    ],
    // dynreplasync.swift: the async record holds an async function pointer.
    "libDynReplAsync.Onone.dylib": [
        "DynReplAsync.fetchReplaced(Swift.Int) async -> Swift.Int": "DynReplAsync.fetch(Swift.Int) async -> Swift.Int",
        "DynReplAsync.Box.slotReplaced.read : Swift.Int": "DynReplAsync.Box.slot.read : Swift.Int",
        "DynReplAsync.Box.slotReplaced.modify : Swift.Int": "DynReplAsync.Box.slot.modify : Swift.Int",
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

/// A replacement calls the declaration it replaced through a thunk that
/// asks the runtime for the implementation it had before:
/// `swift_getOrigOfReplaceable(<the replacement's link entry>)`, then a
/// jump to the result with the arguments forwarded. The records name the
/// declaration; the jump is to its previous implementation, never to its
/// entry, which would run the replacement again.
private let thunkPrefix = "dynamically replaceable thunk for "
private let previousCalls: [String: [String: String]] = [
    "libDynReplProvider.O.dylib": ["DynReplProvider.replacedValue": "DynReplBase.value"],
    "libDynReplProvider.Onone.dylib": ["DynReplProvider.replacedValue": "DynReplBase.value"],
    "libDynReplSame.O.dylib": ["DynReplSame.sameReplaced": "DynReplSame.same", "DynReplSame.twiceReplaced": "DynReplSame.twice"],
    "libDynReplSame.Onone.dylib": ["DynReplSame.sameReplaced": "DynReplSame.same", "DynReplSame.twiceReplaced": "DynReplSame.twice"],
    "libDynReplBase.O.dylib": [:],
    "libDynReplBase.Onone.dylib": [:],
]

@Test(arguments: previousCalls.keys.sorted())
func aReplacementsThunkJumpsToThePreviousImplementationIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let expected = try #require(previousCalls[image])
    let machO = try BinaryLoader.load(path: path)
    let whole = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let stream = await withStableDependencies {
        await Disassembler().disassembleStreaming(machO: machO, transform: { $0 })
    }
    for (label, functions) in [("whole", whole), ("stream", stream)] {
        var marked: [String] = []
        for function in functions {
            let flagged = function.instructions.filter(\.facts.previousImplementation)
            guard function.displayName.hasPrefix(thunkPrefix),
                  let replaced = expected.first(where: { function.displayName.hasPrefix(thunkPrefix + $0.key + "(") })?.value
            else {
                // A method's thunk (its receiver in x20) and a throwing
                // one keep the lookup as it is, and no other function has one.
                #expect(flagged.isEmpty, "\(label) \(function.displayName)")
                #expect(!function.renderStructured().contains("previous implementation"), "\(label) \(function.displayName)")
                continue
            }
            marked.append(function.displayName)
            #expect(flagged.count == 1, "\(label) \(function.displayName)")
            let call = "previous implementation of \(replaced)(arg0)"
            for view in [function.renderStructured(), function.renderPseudo()] {
                let lines = view.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                #expect(lines.contains(call), "\(label) \(function.displayName):\n\(view)")
                // Never the declaration's own name alone: that is its entry.
                #expect(!lines.contains { $0.hasSuffix("\(replaced)(arg0)") && !$0.contains("previous implementation of") },
                        "\(label) \(function.displayName):\n\(view)")
            }
            #expect(function.render().contains("→ previous implementation of \(replaced)(Swift.Int) -> Swift.Int"),
                    "\(label) \(function.displayName):\n\(function.render())")
            #expect(!function.render().contains("→ \(replaced)(Swift.Int)"), "\(label) \(function.displayName)")
            #expect([function].jsonString().contains(call), "\(label) \(function.displayName)")
            // Its annotation too: bare, it reads as a call to the entry.
            let json = [function].jsonString()
            #expect(json.contains("→ previous implementation of \(replaced)(Swift.Int) -> Swift.Int"), "\(label):\n\(json)")
            #expect(!json.contains("→ \(replaced)(Swift.Int)"), "\(label):\n\(json)")
        }
        #expect(marked.count == expected.count, "\(label) \(marked)")
        // dynreplraw.s hands a link entry to a function that is no
        // lookup: its jump stays what it is.
        if image.hasPrefix("libDynReplSame") {
            let other = try #require(functions.first { $0.displayName == "_throughAnotherFunction" })
            #expect(other.renderStructured().contains("indirect_jump(getenv("), "\(label):\n\(other.renderStructured())")
        }
    }
}

@Test func onlyAPlainFreeFunctionsThunkIsResolved() {
    #expect(DynamicReplacementIndex.isPlainFreeFunction("M.f(Swift.Int) -> Swift.Int"))
    #expect(DynamicReplacementIndex.isPlainFreeFunction("M.f() -> ()"))
    // A method takes its receiver in a register its formals do not name.
    #expect(!DynamicReplacementIndex.isPlainFreeFunction("M.T.f() -> Swift.Int"))
    #expect(!DynamicReplacementIndex.isPlainFreeFunction("static M.T.f() -> Swift.Int"))
    #expect(!DynamicReplacementIndex.isPlainFreeFunction("f() -> Swift.Int"))
    #expect(!DynamicReplacementIndex.isPlainFreeFunction("M.f(Swift.Int) throws -> Swift.Int"))
    #expect(!DynamicReplacementIndex.isPlainFreeFunction("M.f(Swift.Int) async -> Swift.Int"))
    #expect(!DynamicReplacementIndex.isPlainFreeFunction("M.f"))
    // Any other symbol kind the demangler prints with a leading word.
    #expect(!DynamicReplacementIndex.isPlainFreeFunction("merged M.f(Swift.Int) -> Swift.Int"))
}

@Test func aLinkEntryNamesItsReplacedDeclarationUnderTheSameRules() {
    func record(_ key: UInt64, _ entry: UInt64) -> DynamicReplacementRecord {
        DynamicReplacementRecord(key: key, keyIsIndirect: false, function: 0x10, chainEntry: entry, flags: 0)
    }
    let names: [UInt64: String] = [1: "M.a()", 2: "M.b()"]
    let records = [record(1, 0x8000), record(2, 0x8010), record(1, 0x8020), record(2, 0x8020), record(9, 0x8030)]
    #expect(DynamicReplacementRecords.declarations(of: records, by: { record, _ in record.chainEntry }) { names[$0.key] }
        == [0x8000: "M.a()", 0x8010: "M.b()"])
}

/// A `dynamic` function's entry asks the runtime for its replacement,
/// `swift_getFunctionReplacement(<its own link entry>, <its own code>)`,
/// and jumps to a non-null answer with its arguments. The answer is
/// whatever replacement it has now, never the function itself. At -O the
/// entry is inlined into a caller, where the same call is a `blr`.
private let replacementCalls: [String: [String: Int]] = [
    "libDynReplBase.O.dylib": ["DynReplBase.value": 2],       // its entry, and inlined into caller
    "libDynReplBase.Onone.dylib": ["DynReplBase.value": 1],
    "libDynReplSame.O.dylib": ["DynReplSame.same": 2, "DynReplSame.twice": 1],   // and dynreplraw.s
    "libDynReplSame.Onone.dylib": ["DynReplSame.same": 2, "DynReplSame.twice": 1],   // and dynreplraw.s
    "libDynReplProvider.O.dylib": [:],
    "libDynReplProvider.Onone.dylib": [:],
]

@Test(arguments: replacementCalls.keys.sorted())
func aDynamicFunctionsEntryJumpsToItsReplacementIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let expected = try #require(replacementCalls[image])
    let machO = try BinaryLoader.load(path: path)
    let whole = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let stream = await withStableDependencies {
        await Disassembler().disassembleStreaming(machO: machO, transform: { $0 })
    }
    for (label, functions) in [("whole", whole), ("stream", stream)] {
        var seen: [String: Int] = [:]
        for function in functions {
            for insn in function.instructions where insn.facts.currentReplacement {
                let name = try #require(DisassembledFunction.calleeName(of: insn))
                let declaration = String(name.prefix { $0 != "(" })
                seen[declaration, default: 0] += 1
                #expect(!insn.facts.previousImplementation)
                let call = "replacement of \(declaration)(arg0)"
                for view in [function.renderStructured(), function.renderPseudo()] {
                    #expect(view.contains(call), "\(label) \(function.displayName):\n\(view)")
                    // Every mention of the call carries the role: an exit
                    // or a binding that names it bare reads as recursion.
                    #expect(!view.replacingOccurrences(of: call, with: "").contains("\(declaration)(arg0)"),
                            "\(label) \(function.displayName):\n\(view)")
                }
                // The jump's own line: the `add` that forms the function's
                // address names it bare, and rightly.
                let site = String(insn.address, radix: 16) + ":"
                let line = try #require(function.render().components(separatedBy: "\n").first {
                    $0.trimmingCharacters(in: .whitespaces).hasPrefix(site)
                })
                #expect(line.contains("→ replacement of \(name)") && !line.contains("→ \(name)"), "\(label): \(line)")
                let json = [function].jsonString()
                #expect(json.contains("\"→ replacement of \(name)") && !json.contains("\"→ \(name)  "), "\(label):\n\(json)")
            }
            if function.instructions.allSatisfy({ !$0.facts.currentReplacement }) {
                #expect(!function.renderStructured().contains("replacement of "), "\(label) \(function.displayName)")
            }
        }
        #expect(seen == expected, "\(label)")
        guard image.hasPrefix("libDynReplSame") else { continue }
        // A method's entry (its receiver in x20) and a throwing function's
        // keep the lookup's result as it is.
        for name in ["DynReplSame.Holder.get() -> Swift.Int", "DynReplSame.risky(Swift.Int) throws -> Swift.Int"] {
            let function = try #require(functions.first { $0.displayName == name })
            #expect(function.renderStructured().contains("swift_getFunctionReplacement("), "\(label) \(name)")
        }
        // dynreplraw.s: one function's link entry with another's code, and
        // a matching pair handed to a function that is no lookup.
        let mismatched = try #require(functions.first { $0.displayName == "_mismatchedEntry" })
        #expect(mismatched.renderStructured().contains("indirect_jump(swift_getFunctionReplacement("),
                "\(label):\n\(mismatched.renderStructured())")
        let other = try #require(functions.first { $0.displayName == "_askAnother" })
        #expect(other.renderStructured().contains("indirect_jump(strcmp("), "\(label):\n\(other.renderStructured())")
        // A branch that consumes the replacement's result names it too.
        let branch = try #require(functions.first { $0.displayName == "_branchOnReplacement" })
        #expect(branch.renderStructured().contains("if (!replacement of DynReplSame.same(arg0)) {"),
                "\(label):\n\(branch.renderStructured())")
    }
}

@Test func aCalleeThatIsNotItsDeclarationsEntrySaysWhatItIs() {
    var facts = Instruction.Facts()
    #expect(facts.calleeRole == nil)
    facts.currentReplacement = true
    #expect(facts.calleeRole == "replacement of ")
    facts = Instruction.Facts()
    facts.previousImplementation = true
    #expect(facts.calleeRole == "previous implementation of ")
}

/// An async replacement is an async function and a replacement, and its
/// header says both.
@Test(arguments: ["libDynReplAsync.O.dylib", "libDynReplAsync.Onone.dylib"])
func anAsyncReplacementKeepsItsAsyncNoteIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first {
        $0.displayName == "DynReplAsync.fetchReplaced(Swift.Int) async -> Swift.Int"
    })
    for view in [function.renderStructured(), function.renderPseudo(), function.render()] {
        let lines = view.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        let asyncNote = try #require(lines.firstIndex { $0.hasPrefix("// async function") }, "\(view)")
        #expect(lines[asyncNote + 1] == "// replaces DynReplAsync.fetch(Swift.Int) async -> Swift.Int  \(replacementNote)", "\(view)")
    }
}

@Test func anAsyncRecordIsKeyedByTheCodeItsFunctionPointerNames() {
    let record = DynamicReplacementRecord(key: 1, keyIsIndirect: false, function: 0x4000, chainEntry: 0x8000, flags: 0)
    let pointers: [UInt64: UInt64] = [0x4000: 0x1000]
    func code(_ declaration: String?) -> UInt64? {
        DynamicReplacementRecords.code(of: record, replacing: declaration) { pointers[$0] }
    }
    #expect(code("M.f(Swift.Int) async -> Swift.Int") == 0x1000)
    #expect(code("M.f(Swift.Int) -> Swift.Int") == 0x4000)
    #expect(code(nil) == 0x4000)
    // An async declaration whose field is no record names no code.
    let stray = DynamicReplacementRecord(key: 1, keyIsIndirect: false, function: 0x5000, chainEntry: 0x8000, flags: 0)
    #expect(DynamicReplacementRecords.code(of: stray, replacing: "M.f() async -> ()") { pointers[$0] } == nil)
    // A record with no address says nothing, and does not disturb another.
    let names: [UInt64: String] = [1: "M.a() async -> ()", 2: "M.b()"]
    let other = DynamicReplacementRecord(key: 2, keyIsIndirect: false, function: 0x6000, chainEntry: 0x8010, flags: 0)
    let table = DynamicReplacementRecords.declarations(of: [stray, other, record], by: { record, replaced in
        DynamicReplacementRecords.code(of: record, replacing: replaced) { pointers[$0] }
    }) { names[$0.key] }
    #expect(table == [0x6000: "M.b()", 0x1000: "M.a() async -> ()"])
}
